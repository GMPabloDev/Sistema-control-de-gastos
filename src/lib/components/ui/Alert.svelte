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
		border-color: rgb(223 140 125 / 55%);
		color: var(--color-expense);
		background: rgb(223 140 125 / 10%);
	}

	.ui-alert--error .ui-alert-mark {
		color: var(--color-canvas);
		background: var(--color-expense);
	}

	.ui-alert--info {
		border-color: rgb(227 182 93 / 45%);
		color: var(--color-text-muted);
		background: rgb(227 182 93 / 8%);
	}

	.ui-alert--info .ui-alert-mark {
		color: var(--color-canvas);
		background: var(--color-accent);
	}

	.ui-alert--success {
		border-color: rgb(145 185 154 / 55%);
		color: var(--color-income);
		background: rgb(145 185 154 / 10%);
	}

	.ui-alert--success .ui-alert-mark {
		color: var(--color-canvas);
		background: var(--color-income);
	}
</style>
