//! Runs Path of Building's calculation code (Lua) as a child process and talks to it
//! over JSON lines on stdin/stdout. See app/engine/engine.lua for the protocol.

use serde_json::{json, Value};
use std::collections::HashMap;
use std::io::{BufRead, BufReader, Write};
use std::path::PathBuf;
use std::process::{Child, ChildStdin, Command, Stdio};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::Duration;
use tokio::sync::{oneshot, watch};

type Reply = Result<Value, String>;
type Pending = Arc<Mutex<HashMap<u64, oneshot::Sender<Reply>>>>;

/// Where the bundled pieces live (all inside the app's resource folder)
pub struct EnginePaths {
    /// luajit executable
    pub luajit: PathBuf,
    /// PoB's src folder; the engine runs with this as its working directory
    pub pob_src: PathBuf,
    /// app/engine/engine.lua
    pub script: PathBuf,
    /// folder holding lua-utf8 (.dll / .so)
    pub native_libs: PathBuf,
}

struct Running {
    child: Child,
    stdin: ChildStdin,
    ready: watch::Receiver<bool>,
}

pub struct Engine {
    paths: EnginePaths,
    running: Mutex<Option<Running>>,
    pending: Pending,
    next_id: AtomicU64,
}

impl Engine {
    pub fn new(paths: EnginePaths) -> Self {
        Engine {
            paths,
            running: Mutex::new(None),
            pending: Arc::new(Mutex::new(HashMap::new())),
            next_id: AtomicU64::new(1),
        }
    }

    fn spawn(&self) -> Result<Running, String> {
        let lib_ext = if cfg!(windows) { "dll" } else { "so" };
        let cpath = format!("{}/?.{};;", self.paths.native_libs.display(), lib_ext);
        let mut command = Command::new(&self.paths.luajit);
        command
            .arg(&self.paths.script)
            .current_dir(&self.paths.pob_src)
            .env(
                "LUA_PATH",
                "../runtime/lua/?.lua;../runtime/lua/?/init.lua;./?.lua;;",
            )
            .env("LUA_CPATH", cpath)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped());
        #[cfg(windows)]
        {
            use std::os::windows::process::CommandExt;
            const CREATE_NO_WINDOW: u32 = 0x0800_0000;
            command.creation_flags(CREATE_NO_WINDOW);
        }
        let mut child = command
            .spawn()
            .map_err(|e| format!("Couldn't start the calculation engine: {e}"))?;
        let stdin = child.stdin.take().ok_or("engine stdin unavailable")?;
        let stdout = child.stdout.take().ok_or("engine stdout unavailable")?;
        let stderr = child.stderr.take().ok_or("engine stderr unavailable")?;

        let (ready_tx, ready_rx) = watch::channel(false);
        let pending = self.pending.clone();
        thread::spawn(move || {
            for line in BufReader::new(stdout).lines() {
                let Ok(line) = line else { break };
                let Ok(message) = serde_json::from_str::<Value>(line.trim()) else {
                    continue;
                };
                if message.get("event").and_then(Value::as_str) == Some("ready") {
                    let _ = ready_tx.send(true);
                    continue;
                }
                let Some(id) = message.get("id").and_then(Value::as_u64) else {
                    continue;
                };
                if let Some(waiter) = pending.lock().unwrap().remove(&id) {
                    let reply = match message.get("error") {
                        Some(err) => Err(err.as_str().unwrap_or("Engine error").to_string()),
                        None => Ok(message.get("result").cloned().unwrap_or(Value::Null)),
                    };
                    let _ = waiter.send(reply);
                }
            }
            // The engine stopped: fail anything still waiting
            for (_, waiter) in pending.lock().unwrap().drain() {
                let _ = waiter.send(Err(
                    "The calculation engine stopped. Please try again.".into()
                ));
            }
        });
        // Keep stderr drained so the engine never blocks on a full pipe
        thread::spawn(move || {
            for line in BufReader::new(stderr).lines() {
                let Ok(line) = line else { break };
                if cfg!(debug_assertions) {
                    eprintln!("[engine] {line}");
                }
            }
        });
        Ok(Running {
            child,
            stdin,
            ready: ready_rx,
        })
    }

    /// Send one request and wait for its reply. Starts (or restarts) the engine as needed.
    pub async fn call(&self, method: &str, params: Value) -> Reply {
        let id = self.next_id.fetch_add(1, Ordering::Relaxed);
        let (tx, rx) = oneshot::channel();
        let mut ready = {
            let mut guard = self.running.lock().unwrap();
            let alive = match guard.as_mut() {
                Some(running) => matches!(running.child.try_wait(), Ok(None)),
                None => false,
            };
            if !alive {
                *guard = Some(self.spawn()?);
            }
            guard.as_ref().unwrap().ready.clone()
        };
        // Startup loads PoB's data files; give it time on slow machines
        let wait = async {
            while !*ready.borrow() {
                if ready.changed().await.is_err() {
                    return Err("The calculation engine didn't start.".to_string());
                }
            }
            Ok(())
        };
        tokio::time::timeout(Duration::from_secs(120), wait)
            .await
            .map_err(|_| "The calculation engine took too long to start.".to_string())??;

        self.pending.lock().unwrap().insert(id, tx);
        {
            let mut guard = self.running.lock().unwrap();
            let running = guard.as_mut().ok_or("engine not running")?;
            let line = json!({ "id": id, "method": method, "params": params }).to_string();
            if let Err(e) = writeln!(running.stdin, "{line}").and_then(|_| running.stdin.flush()) {
                self.pending.lock().unwrap().remove(&id);
                return Err(format!("Couldn't talk to the calculation engine: {e}"));
            }
        }
        rx.await
            .unwrap_or_else(|_| Err("The calculation engine stopped. Please try again.".into()))
    }

    pub fn shutdown(&self) {
        if let Some(mut running) = self.running.lock().unwrap().take() {
            let _ = running.child.kill();
        }
    }
}
