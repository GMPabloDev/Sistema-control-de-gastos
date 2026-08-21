<script lang="ts">
	import type { HTMLInputAttributes } from 'svelte/elements';

	let {
		value = $bindable(''),
		id,
		label,
		name,
		type = 'text',
		description,
		error,
		placeholder,
		autocomplete,
		inputmode,
		required = false,
		disabled = false,
		readonly = false,
		maxlength,
		min,
		max,
		step,
		pattern,
		actionLabel,
		actionPressed,
		onaction
	}: {
		value?: string;
		id: string;
		label: string;
		name?: string;
		type?: 'text' | 'email' | 'password' | 'search' | 'url' | 'tel' | 'number' | 'date';
		description?: string;
		error?: string | null;
		placeholder?: string;
		autocomplete?: HTMLInputAttributes['autocomplete'];
		inputmode?: 'none' | 'text' | 'decimal' | 'numeric' | 'tel' | 'search' | 'email' | 'url';
		required?: boolean;
		disabled?: boolean;
		readonly?: boolean;
		maxlength?: number;
		min?: string | number;
		max?: string | number;
		step?: string | number;
		pattern?: string;
		actionLabel?: string;
		actionPressed?: boolean;
		onaction?: () => void;
	} = $props();

	const describedBy = $derived(
		[description ? `${id}-description` : '', error ? `${id}-error` : ''].filter(Boolean).join(' ') || undefined
	);
</script>

<div class="ui-field">
	<label class="ui-field-label" for={id}>{label}</label>
	{#if description}
		<p class="ui-field-description" id={`${id}-description`}>{description}</p>
	{/if}

	<div class="ui-field-control">
		<input
			{id}
			{name}
			{type}
			bind:value
			{placeholder}
			{autocomplete}
			{inputmode}
			{required}
			{disabled}
			{readonly}
			{maxlength}
			{min}
			{max}
			{step}
			{pattern}
			aria-describedby={describedBy}
			aria-invalid={error ? 'true' : undefined}
			class:error={Boolean(error)}
		/>
		{#if actionLabel}
			<button
				class="ui-field-action"
				type="button"
				onclick={onaction}
				aria-label={actionLabel}
				aria-pressed={actionPressed}
				disabled={disabled}
			>
				{actionLabel}
			</button>
		{/if}
	</div>

	{#if error}
		<p class="ui-field-error" id={`${id}-error`} role="alert">{error}</p>
	{/if}
</div>

<style>
	.ui-field {
		display: grid;
		gap: var(--space-2);
	}

	.ui-field-label {
		color: var(--color-text);
		font-size: 0.9rem;
		font-weight: 700;
	}

	.ui-field-description,
	.ui-field-error {
		margin: 0;
		font-size: 0.85rem;
		line-height: 1.45;
	}

	.ui-field-description {
		color: var(--color-text-muted);
	}

	.ui-field-error {
		color: var(--color-status-error);
	}

	.ui-field-control {
		position: relative;
	}

	.ui-field-control input {
		box-sizing: border-box;
		width: 100%;
		min-height: var(--touch-target-min);
		padding: var(--space-3) var(--space-3);
		border: 1px solid var(--color-border);
		border-radius: var(--radius-sm);
		color: var(--color-text);
		background: var(--color-surface-raised);
	}

	.ui-field-control input:focus {
		border-color: var(--color-accent);
	}

	.ui-field-control input.error {
		border-color: var(--color-status-error);
	}

	.ui-field-control input:has(+ .ui-field-action) {
		padding-right: 6rem;
	}

	.ui-field-action {
		position: absolute;
		top: 50%;
		right: var(--space-2);
		min-height: var(--touch-target-min);
		padding: var(--space-2);
		transform: translateY(-50%);
		border: 0;
		border-radius: var(--radius-sm);
		color: var(--color-accent-strong);
		background: transparent;
		font: inherit;
		font-size: 0.8rem;
		font-weight: 700;
	}

	.ui-field-action:hover:not(:disabled) {
		background: var(--color-accent-surface);
	}
</style>
