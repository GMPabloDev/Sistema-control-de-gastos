<script lang="ts">
	import favicon from '$lib/assets/favicon.svg';

	type Props = {
		href?: string;
		compact?: boolean;
		showName?: boolean;
		class?: string;
	};

	let { href = '/', compact = false, showName = true, class: className = '' }: Props = $props();
</script>

<a class={`app-brand ${compact ? 'app-brand--compact' : ''} ${className}`} href={href}>
	<span class="app-brand-mark"><img src={favicon} alt="" /></span>
	{#if showName}
		<span class="app-brand-name">CashPT</span>
	{/if}
</a>

<style>
	.app-brand {
		display: inline-flex;
		align-items: center;
		gap: var(--space-3);
		min-height: var(--touch-target-min);
		color: var(--color-text);
		font-size: 1.05rem;
		font-weight: 700;
		letter-spacing: -0.02em;
		text-decoration: none;
	}

	.app-brand-mark {
		display: grid;
		place-items: center;
		height: 2.25rem;
		width: 2.25rem;
		border: 1px solid var(--color-accent-border);
		border-radius: var(--radius-md);
		color: var(--color-accent);
		background: var(--color-surface-raised);
	}

	.app-brand-mark img {
		display: block;
		height: 100%;
		width: 100%;
		border-radius: inherit;
	}

	.app-brand--compact {
		gap: var(--space-2);
		font-size: 0.95rem;
	}

	.app-brand--compact .app-brand-mark {
		height: 1.75rem;
		width: 1.75rem;
		border-radius: var(--radius-sm);
	}

	.app-brand:hover .app-brand-mark {
		border-color: var(--color-accent);
		color: var(--color-accent-strong);
	}
</style>
