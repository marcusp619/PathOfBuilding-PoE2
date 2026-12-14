//! PoB2 Simple desktop shell: hosts the React UI and offers it a few services —
//! the calculation engine, build-code encoding, outbound HTTP to the trade site,
//! opening links in the user's browser, and updating itself from GitHub releases.

mod engine;

use base64::alphabet;
use base64::engine::{general_purpose, DecodePaddingMode, GeneralPurpose, GeneralPurposeConfig};
use base64::Engine as _;
use engine::{Engine, EnginePaths};
use flate2::read::ZlibDecoder;
use flate2::write::{GzEncoder, ZlibEncoder};
use flate2::Compression;
use serde_json::{json, Value};
use std::collections::HashMap;
use std::io::{Read, Write};
use tauri::{Manager, State};
use tauri_plugin_opener::OpenerExt;

/// Base64url that accepts codes with or without '=' padding
const B64_LENIENT: GeneralPurpose = GeneralPurpose::new(
    &alphabet::URL_SAFE,
    GeneralPurposeConfig::new().with_decode_padding_mode(DecodePaddingMode::Indifferent),
);

const ALLOWED_HOSTS: &[&str] = &[
    "www.pathofexile.com",
    "pathofexile.com",
    "pobb.in",
    "poe.ninja",
];
const USER_AGENT: &str = "PoB2-Simple/0.1 (github.com/marcusp619/PathOfBuilding-PoE2)";

#[tauri::command]
async fn engine(
    state: State<'_, Engine>,
    method: String,
    params: Option<Value>,
) -> Result<Value, String> {
    state.call(&method, params.unwrap_or(Value::Null)).await
}

/// Build code -> XML (base64url + zlib)
#[tauri::command]
fn decode(code: String) -> Result<Value, String> {
    let cleaned: String = code.trim().chars().filter(|c| !c.is_whitespace()).collect();
    let cleaned = cleaned.replace('+', "-").replace('/', "_");
    let bytes = B64_LENIENT
        .decode(cleaned)
        .map_err(|_| "That isn't a valid build code.")?;
    let mut xml = String::new();
    ZlibDecoder::new(&bytes[..])
        .read_to_string(&mut xml)
        .map_err(|_| "That isn't a valid build code.")?;
    Ok(json!({ "xml": xml }))
}

/// XML -> build code
#[tauri::command]
fn encode(xml: String) -> Result<Value, String> {
    let mut encoder = ZlibEncoder::new(Vec::new(), Compression::default());
    encoder
        .write_all(xml.as_bytes())
        .map_err(|e| e.to_string())?;
    let bytes = encoder.finish().map_err(|e| e.to_string())?;
    Ok(json!({ "code": general_purpose::URL_SAFE.encode(bytes) }))
}

/// Trade-site links carry the query gzipped and base64url encoded
#[tauri::command]
fn gzip(text: String) -> Result<Value, String> {
    let mut encoder = GzEncoder::new(Vec::new(), Compression::default());
    encoder
        .write_all(text.as_bytes())
        .map_err(|e| e.to_string())?;
    let bytes = encoder.finish().map_err(|e| e.to_string())?;
    Ok(json!({ "value": general_purpose::URL_SAFE.encode(bytes) }))
}

#[tauri::command]
async fn http(
    method: Option<String>,
    url: String,
    body: Option<String>,
    headers: Option<HashMap<String, String>>,
) -> Result<Value, String> {
    let parsed = url::Url::parse(&url).map_err(|_| "Bad address")?;
    let host = parsed.host_str().unwrap_or_default();
    if parsed.scheme() != "https" || !ALLOWED_HOSTS.contains(&host) {
        return Err(format!("Not allowed to contact {host}"));
    }
    let client = http_client()?;
    let method = reqwest::Method::from_bytes(method.as_deref().unwrap_or("GET").as_bytes())
        .map_err(|_| "Bad method")?;
    let mut request = client.request(method, parsed);
    for (name, value) in headers.unwrap_or_default() {
        request = request.header(name, value);
    }
    if let Some(body) = body {
        request = request.body(body);
    }
    let response = request
        .send()
        .await
        .map_err(|e| format!("Network error: {e}"))?;
    let status = response.status().as_u16();
    let text = response.text().await.map_err(|e| e.to_string())?;
    Ok(json!({ "status": status, "body": text }))
}

const RELEASES_API: &str =
    "https://api.github.com/repos/marcusp619/PathOfBuilding-PoE2/releases?per_page=30";
const DOWNLOAD_PREFIX: &str =
    "https://github.com/marcusp619/PathOfBuilding-PoE2/releases/download/app-v";

fn http_client() -> Result<reqwest::Client, String> {
    reqwest::Client::builder()
        .user_agent(USER_AGENT)
        .build()
        .map_err(|e| e.to_string())
}

/// "0.1.10" -> [0, 1, 10]; anything after a '-' (pre-release label) is ignored
fn version_parts(version: &str) -> Vec<u64> {
    version
        .split('-')
        .next()
        .unwrap_or_default()
        .split('.')
        .map(|part| part.parse().unwrap_or(0))
        .collect()
}

fn is_newer(candidate: &str, current: &str) -> bool {
    version_parts(candidate) > version_parts(current)
}

/// Look for a newer app-v* release on GitHub with a Windows installer attached
#[tauri::command]
async fn check_update(app: tauri::AppHandle) -> Result<Value, String> {
    let current = app.package_info().version.to_string();
    let response = http_client()?
        .get(RELEASES_API)
        .header("Accept", "application/vnd.github+json")
        .send()
        .await
        .map_err(|e| format!("Couldn't check for updates: {e}"))?;
    if !response.status().is_success() {
        return Ok(json!({ "available": false, "current": current }));
    }
    let text = response.text().await.map_err(|e| e.to_string())?;
    let releases: Vec<Value> = serde_json::from_str(&text).map_err(|e| e.to_string())?;
    let mut best: Option<(String, Value)> = None;
    for release in releases {
        if release["draft"].as_bool().unwrap_or(false) {
            continue;
        }
        let Some(version) = release["tag_name"]
            .as_str()
            .and_then(|tag| tag.strip_prefix("app-v"))
        else {
            continue;
        };
        let installer = release["assets"].as_array().and_then(|assets| {
            assets.iter().find_map(|asset| {
                let name = asset["name"].as_str()?;
                let url = asset["browser_download_url"].as_str()?;
                (name.ends_with("-setup.exe") && url.starts_with(DOWNLOAD_PREFIX))
                    .then(|| url.to_string())
            })
        });
        let Some(installer) = installer else { continue };
        let newer_than_best = best.as_ref().map_or(true, |(v, _)| is_newer(version, v));
        if is_newer(version, &current) && newer_than_best {
            best = Some((
                version.to_string(),
                json!({
                    "available": true,
                    "current": current,
                    "version": version,
                    "notes": release["body"].as_str().unwrap_or_default(),
                    "page": release["html_url"].as_str().unwrap_or_default(),
                    "download": installer,
                }),
            ));
        }
    }
    Ok(best
        .map(|(_, info)| info)
        .unwrap_or_else(|| json!({ "available": false, "current": current })))
}

/// Download the new installer, start it, and close the app so it can replace the files
#[tauri::command]
async fn install_update(app: tauri::AppHandle, url: String) -> Result<(), String> {
    if !url.starts_with(DOWNLOAD_PREFIX) || !url.ends_with("-setup.exe") {
        return Err("That isn't a PoB2 Simple installer".into());
    }
    let response = http_client()?
        .get(&url)
        .send()
        .await
        .map_err(|e| format!("Download failed: {e}"))?;
    if !response.status().is_success() {
        return Err(format!("Download failed ({})", response.status()));
    }
    let bytes = response
        .bytes()
        .await
        .map_err(|e| format!("Download failed: {e}"))?;
    let file_name = url.rsplit('/').next().unwrap_or("PoB2-Simple-setup.exe");
    let path = std::env::temp_dir().join(file_name);
    std::fs::write(&path, &bytes).map_err(|e| format!("Couldn't save the installer: {e}"))?;
    std::process::Command::new(&path)
        .spawn()
        .map_err(|e| format!("Couldn't start the installer: {e}"))?;
    app.exit(0);
    Ok(())
}

#[tauri::command]
fn open_url(app: tauri::AppHandle, url: String) -> Result<(), String> {
    if !url.starts_with("https://") {
        return Err("Only https links can be opened".into());
    }
    app.opener()
        .open_url(url, None::<&str>)
        .map_err(|e| e.to_string())
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .plugin(tauri_plugin_opener::init())
        .setup(|app| {
            let resources = app.path().resource_dir()?;
            let pob = resources.join("pob");
            let luajit_name = if cfg!(windows) {
                "luajit.exe"
            } else {
                "luajit"
            };
            let paths = EnginePaths {
                luajit: resources.join("luajit").join(luajit_name),
                pob_src: pob.join("src"),
                script: pob.join("app").join("engine").join("engine.lua"),
                native_libs: resources.join("luajit"),
            };
            app.manage(Engine::new(paths));
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![
            engine, decode, encode, gzip, http, open_url
        ])
        .build(tauri::generate_context!())
        .expect("error while building the app")
        .run(|app, event| {
            if let tauri::RunEvent::Exit = event {
                app.state::<Engine>().shutdown();
            }
        });
}

#[cfg(test)]
mod tests {
    use super::is_newer;

    #[test]
    fn compares_versions_numerically() {
        assert!(is_newer("0.1.1", "0.1.0"));
        assert!(is_newer("0.1.10", "0.1.9"));
        assert!(is_newer("0.2.0", "0.1.99"));
        assert!(!is_newer("0.1.0", "0.1.0"));
        assert!(!is_newer("0.1.0-beta", "0.1.0"));
    }
}
