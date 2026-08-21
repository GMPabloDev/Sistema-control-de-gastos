<script lang="ts">
	import type { Snippet } from 'svelte';

	type Props = {
		children: Snippet;
		tone?: 'error' | 'info' | 'success';
		class?: string;
	};

	let { children, tone = 'info', class: className = '' }: Props = $props();
	const role = $derived(tone === 'error' ? 'alert' : 'status');
	const live = $derived(tone === 'error' ? 'assertive' : 'polite');
</script>

<div class={`ui-alert ui-alert--${tone} ${className}`} {role} aria-live={live} aria-atomic="true">
	<span class="ui-alert-mark" aria-hidden="true">{tone === 'error' ? '!' : tone === 'success' ? '✓' : 'i'}</span>
	<div class="ui-alert-content">{@render children()}</div>
</div>

<style>
	.ui-alert {
		display: flex;
		align-items: flex-start;
		gap: var(--space-3);
		padding: var(--space-3);
		border: 1px solid var(--color-border);
		border-radius: var(--radius-sm);
		line-height: 1.45;
	}

	.ui-alert-mark {
		display: grid;
		place-items: center;
		flex: 0 0 auto;
		height: 1.25rem;
		width: 1.25rem;
		border-radius: 50%;
		font-size: 0.8rem;
		font-weight: 700;
	}

	.ui-alert-content {
		min-width: 0;
	}

	.ui-alert--error {
		border-color: var(--color-status-error-border);
		color: var(--color-status-error);
		background: var(--color-status-error-surface);
	}

	.ui-alert--error .ui-alert-mark {
		color: var(--color-canvas);
		background: var(--color-status-error);
	}

	.ui-alert--info {
		border-color: var(--color-status-info-border);
		color: var(--color-status-info);
		background: var(--color-status-info-surface);
	}

	.ui-alert--info .ui-alert-mark {
		color: var(--color-canvas);
		background: var(--color-status-info);
	}

	.ui-alert--success {
		border-color: var(--color-status-success-border);
		color: var(--color-status-success);
		background: var(--color-status-success-surface);
	}

	.ui-alert--success .ui-alert-mark {
		color: var(--color-canvas);
		background: var(--color-status-success);
	}
</style>
