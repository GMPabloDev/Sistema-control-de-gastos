<script lang="ts">
	import { goto } from '$app/navigation';
	import { auth } from '$lib/auth/auth.svelte';
	import AppNavigation from '$lib/components/shell/AppNavigation.svelte';
	import PageState from '$lib/components/ui/PageState.svelte';

	let { children } = $props();
	let signingOut = $state(false);
	let signOutError = $state<string | null>(null);

	$effect(() => {
		if (auth.state.status !== 'unauthenticated') return;

		const destination = `${window.location.pathname}${window.location.search}${window.location.hash}`;
		const redirectTo = destination === '/login' ? '/' : `/login?redirectTo=${encodeURIComponent(destination)}`;
		void goto(redirectTo, { replaceState: true });
	});

	async function handleSignOut() {
		signingOut = true;
		signOutError = null;
		const error = await auth.signOut();

		if (!error) {
			await goto('/login', { replaceState: true });
			return;
		}

		signingOut = false;
		signOutError = error;
	}
</script>

{#if auth.state.status === 'initializing'}
	<PageState kind="session" />
{:else if auth.state.status === 'authenticated'}
	<div class="app-layout">
		<AppNavigation signOutError={signOutError} signingOut={signingOut} onSignOut={handleSignOut} />
		<div class="app-content" id="main-content" tabindex="-1">
			{@render children()}
		</div>
	</div>
{/if}
