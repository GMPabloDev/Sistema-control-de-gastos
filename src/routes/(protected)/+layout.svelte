<script lang="ts">
	import { page } from '$app/state';
	import { goto } from '$app/navigation';
	import { auth } from '$lib/auth/auth.svelte';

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
	<div class="page-state" aria-live="polite">Verificando sesión…</div>
{:else if auth.state.status === 'authenticated'}
	<div class="app-layout">
		<header class="app-header">
			<a class="app-brand" href="/">CashPT</a>

			<nav class="app-nav" aria-label="Navegación principal">
				<a href="/" aria-current={page.url.pathname === '/' ? 'page' : undefined}>Cuentas</a>
				<a href="/movements" aria-current={page.url.pathname === '/movements' ? 'page' : undefined}>Movimientos</a>
				<a href="/transfers" aria-current={page.url.pathname === '/transfers' ? 'page' : undefined}>Transferencias</a>
				<a href="/categories" aria-current={page.url.pathname === '/categories' ? 'page' : undefined}>Categorías</a>
				<a href="/payment-channels" aria-current={page.url.pathname === '/payment-channels' ? 'page' : undefined}>Canales de pago</a>
				<a href="/reports" aria-current={page.url.pathname === '/reports' ? 'page' : undefined}>Reportes</a>
			</nav>

			<div class="app-header-actions">
				<span class="user-email">{auth.state.user?.email}</span>
				<button class="secondary-button compact-button" type="button" disabled={signingOut} onclick={handleSignOut}>
					{signingOut ? 'Cerrando sesión…' : 'Cerrar sesión'}
				</button>
			</div>
		</header>

		{#if signOutError}
			<p class="error-message app-header-error" role="alert">{signOutError}</p>
		{/if}

		{@render children()}
	</div>
{/if}
