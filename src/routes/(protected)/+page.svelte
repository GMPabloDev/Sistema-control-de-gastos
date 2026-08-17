<script lang="ts">
	import { goto } from '$app/navigation';
	import { auth } from '$lib/auth/auth.svelte';

	let error = $state<string | null>(null);
	let signingOut = $state(false);

	async function handleSignOut() {
		signingOut = true;
		error = await auth.signOut();

		if (!error) {
			await goto('/login', { replaceState: true });
			return;
		}

		signingOut = false;
	}
</script>

<svelte:head>
	<title>CashPT</title>
</svelte:head>

<main class="app-shell">
	<section class="welcome-card" aria-labelledby="welcome-title">
		<div>
			<p class="eyebrow">CashPT</p>
			<h1 id="welcome-title">Sesión protegida</h1>
			<p class="muted-text">La aplicación está lista para incorporar tus finanzas.</p>
		</div>

		<div class="account-row">
			<span class="user-email">{auth.state.user?.email}</span>
			<button class="secondary-button" type="button" disabled={signingOut} onclick={handleSignOut}>
				{signingOut ? 'Cerrando sesión…' : 'Cerrar sesión'}
			</button>
		</div>

		{#if error}
			<p class="error-message" role="alert">{error}</p>
		{/if}
	</section>
</main>
