<script lang="ts">
	import { goto } from '$app/navigation';
	import { auth } from '$lib/auth/auth.svelte';

	let { children } = $props();

	$effect(() => {
		if (auth.state.status !== 'unauthenticated') return;

		const destination = `${window.location.pathname}${window.location.search}${window.location.hash}`;
		const redirectTo = destination === '/login' ? '/' : `/login?redirectTo=${encodeURIComponent(destination)}`;
		void goto(redirectTo, { replaceState: true });
	});
</script>

{#if auth.state.status === 'initializing'}
	<div class="page-state" aria-live="polite">Verificando sesión…</div>
{:else if auth.state.status === 'authenticated'}
	{@render children()}
{/if}
