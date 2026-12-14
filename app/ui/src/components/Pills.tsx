import React from "react";

interface PillsProps<T extends string> {
	label?: string;
	options: { id: T; label: string }[];
	value: T;
	onChange: (id: T) => void;
	size?: "sm" | "md";
}

// A row of toggle chips, like Mobalytics' role and rank filters
export function Pills<T extends string>({ label, options, value, onChange, size = "md" }: PillsProps<T>) {
	return (
		<div className={`pills pills-${size}`} role="radiogroup" aria-label={label}>
			{label && <span className="pills-label">{label}</span>}
			{options.map((option) => (
				<button
					key={option.id}
					role="radio"
					aria-checked={option.id === value}
					className={option.id === value ? "pill active" : "pill"}
					onClick={() => onChange(option.id)}
				>
					{option.label}
				</button>
			))}
		</div>
	);
}
