<script lang="ts">
	import { goto } from '$app/navigation';
	import { page } from '$app/state';
	import { auth } from '$lib/auth/auth.svelte';

	let email = $state('');
	let password = $state('');
	let error = $state<string | null>(null);
	let submitting = $state(false);

	const redirectPath = $derived(getSafeRedirect(page.url.searchParams.get('redirectTo')));

	$effect(() => {
		if (auth.state.status === 'authenticated') {
			void goto(redirectPath, { replaceState: true });
		}
	});

	async function handleSubmit(event: SubmitEvent) {
		event.preventDefault();
		error = null;
		submitting = true;

		error = await auth.signIn(email.trim(), password);
		if (error) {
			submitting = false;
		}
	}

	function getSafeRedirect(value: string | null) {
		if (!value || !value.startsWith('/') || value.startsWith('//')) return '/';

		try {
			const target = new URL(value, window.location.origin);
			const isLoginRoute = target.pathname === '/login';

			if (
				target.origin !== window.location.origin ||
				isLoginRoute ||
				target.pathname.startsWith('/login/')
			) {
				return '/';
			}

			return `${target.pathname}${target.search}${target.hash}`;
		} catch {
			return '/';
		}
	}
</script>

<svelte:head>
	<title>Iniciar sesión | CashPT</title>
</svelte:head>

<main class="auth-shell">
	<section class="auth-card" aria-labelledby="login-title">
		<div class="auth-heading">
			<p class="eyebrow">CashPT</p>
			<h1 id="login-title">Iniciar sesión</h1>
			<p class="muted-text">Accedé para consultar tu información financiera.</p>
		</div>

		{#if auth.state.status === 'initializing'}
			<p class="page-state" aria-live="polite">Verificando sesión…</p>
		{:else}
			<form onsubmit={handleSubmit}>
				<div class="form-field">
					<label for="email">Email</label>
					<input
						id="email"
						name="email"
						type="email"
						autocomplete="username"
						bind:value={email}
						required
						disabled={submitting}
					/>
				</div>

				<div class="form-field">
					<label for="password">Contraseña</label>
					<input
						id="password"
						name="password"
						type="password"
						autocomplete="current-password"
						bind:value={password}
						required
						disabled={submitting}
					/>
				</div>

				{#if error}
					<p class="error-message" role="alert">{error}</p>
				{/if}

				<button class="primary-button" type="submit" disabled={submitting}>
					{submitting ? 'Ingresando…' : 'Ingresar'}
				</button>
			</form>
		{/if}
	</section>
</main>
