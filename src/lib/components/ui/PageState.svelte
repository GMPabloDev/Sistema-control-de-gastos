<script lang="ts">
	import AppBrand from './AppBrand.svelte';

	type Props = {
		kind: 'session' | 'loading';
		message?: string;
	};

	let { kind, message = kind === 'session' ? 'Verificando sesión…' : 'Cargando…' }: Props = $props();
</script>

<div class={`ui-page-state ui-page-state--${kind}`} role="status" aria-live="polite" aria-busy="true">
	{#if kind === 'session'}
		<AppBrand compact />
	{/if}
	<span class="ui-page-state-spinner" aria-hidden="true"></span>
	<span>{message}</span>
</div>

<style>
	.ui-page-state {
		display: grid;
		place-items: center;
		gap: var(--space-4);
		min-height: 12rem;
		padding: var(--space-8);
		color: var(--color-text-muted);
		text-align: center;
	}

	.ui-page-state--session {
		min-height: 100vh;
		align-content: center;
	}

	.ui-page-state-spinner {
		height: 1.25rem;
		width: 1.25rem;
		border: 2px solid var(--color-border);
		border-top-color: var(--color-accent);
		border-radius: 50%;
		animation: ui-page-state-spin 700ms linear infinite;
	}

	@keyframes ui-page-state-spin {
		to {
			transform: rotate(360deg);
		}
	}
</style>
