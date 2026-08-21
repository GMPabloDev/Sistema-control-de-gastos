<script lang="ts">
	import type { Snippet } from 'svelte';
	import AppIcon, { type AppIconName } from './AppIcon.svelte';

	type Props = {
		children: Snippet;
		variant?: 'primary' | 'secondary' | 'ghost';
		icon?: AppIconName;
		loading?: boolean;
		disabled?: boolean;
		type?: 'button' | 'submit' | 'reset';
		name?: string;
		value?: string;
		id?: string;
		class?: string;
		ariaLabel?: string;
		ariaDescribedby?: string;
		ariaExpanded?: boolean;
		ariaControls?: string;
		onclick?: (event: MouseEvent) => void;
	};

	let {
		children,
		variant = 'primary',
		icon,
		loading = false,
		disabled = false,
		type = 'button',
		name,
		value,
		id,
		class: className = '',
		ariaLabel,
		ariaDescribedby,
		ariaExpanded,
		ariaControls,
		onclick
	}: Props = $props();
</script>

<button
	{id}
	{name}
	{value}
	{type}
	{onclick}
	disabled={disabled || loading}
	aria-label={ariaLabel}
	aria-describedby={ariaDescribedby}
	aria-expanded={ariaExpanded}
	aria-controls={ariaControls}
	aria-busy={loading ? 'true' : undefined}
	class={`ui-button ui-button--${variant} ${className}`}
	>
	{#if loading}
		<span class="ui-button-spinner" aria-hidden="true"></span>
	{:else if icon}
		<AppIcon name={icon} size="sm" />
	{/if}
	<span class="ui-button-label">{@render children()}</span>
</button>

<style>
	.ui-button {
		display: inline-flex;
		align-items: center;
		justify-content: center;
		gap: var(--space-2);
		min-height: var(--touch-target-min);
		padding: var(--space-3) var(--space-4);
		border: 1px solid transparent;
		border-radius: var(--radius-md);
		font: inherit;
		font-weight: 700;
		line-height: 1.2;
		text-decoration: none;
		transition:
			background-color 150ms ease,
			border-color 150ms ease,
			color 150ms ease,
			transform 150ms ease;
	}

	.ui-button:hover:not(:disabled) {
		transform: translateY(-1px);
	}

	.ui-button:disabled {
		cursor: not-allowed;
		transform: none;
		opacity: 1;
		color: var(--color-text-muted);
		border-color: var(--color-border);
		background: var(--color-surface);
	}

	.ui-button[aria-busy='true'] {
		cursor: progress;
	}

	.ui-button--primary {
		color: var(--color-on-accent);
		border-color: var(--color-accent);
		background: var(--color-accent);
	}

	.ui-button--primary:hover:not(:disabled) {
		background: var(--color-accent-strong);
	}

	.ui-button--secondary {
		color: var(--color-text);
		border-color: var(--color-border-strong);
		background: var(--color-surface);
	}

	.ui-button--secondary:hover:not(:disabled) {
		border-color: var(--color-accent);
		background: var(--color-surface-raised);
	}

	.ui-button--ghost {
		color: var(--color-text-muted);
		background: transparent;
	}

	.ui-button--ghost:hover:not(:disabled) {
		color: var(--color-text);
		background: var(--color-accent-surface);
	}

	.ui-button-label {
		display: inline-flex;
		align-items: center;
	}

	.ui-button-spinner {
		height: 0.9rem;
		width: 0.9rem;
		border: 2px solid currentColor;
		border-right-color: transparent;
		border-radius: 50%;
		animation: ui-button-spin 700ms linear infinite;
	}

	@keyframes ui-button-spin {
		to {
			transform: rotate(360deg);
		}
	}
</style>
