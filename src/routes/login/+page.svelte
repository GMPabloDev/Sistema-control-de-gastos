<script lang="ts">
	import { goto } from '$app/navigation';
	import { page } from '$app/state';
	import { auth } from '$lib/auth/auth.svelte';
	import { Alert, AppBrand, Button, PageState, Surface, TextField } from '$lib/components/ui';

	let email = $state('');
	let password = $state('');
	let showPassword = $state(false);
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

{#if auth.state.status === 'initializing'}
	<main class="auth-shell">
		<PageState kind="session" />
	</main>
{:else}
	<main class="login-shell">
		<section class="login-intro" aria-labelledby="login-title">
			<AppBrand />
			<p class="login-kicker">Tu espacio financiero</p>
			<h1 id="login-title">Una mirada clara a tu dinero.</h1>
			<p class="login-intro-copy">
				Registra lo que entra y sale, y vuelve a tus decisiones con información que te sirva.
			</p>
			<p class="login-intro-note">Datos personales. Una herramienta hecha para tu forma de administrar.</p>
		</section>

		<Surface as="section" variant="raised" class="login-panel" aria-labelledby="login-form-title">
			<div class="login-panel-heading">
				<AppBrand compact showName={false} />
				<p class="eyebrow">Acceso privado</p>
				<h2 id="login-form-title">Iniciar sesión</h2>
				<p class="muted-text">Ingresa para consultar tu información financiera.</p>
			</div>

			<form onsubmit={handleSubmit} aria-describedby={error ? 'login-error' : undefined}>
				<TextField
					id="email"
					name="email"
					label="Email"
					type="email"
					autocomplete="username"
					bind:value={email}
					required
					disabled={submitting}
				/>

				<TextField
					id="password"
					name="password"
					label="Contraseña"
					type={showPassword ? 'text' : 'password'}
					autocomplete="current-password"
					bind:value={password}
					actionLabel={showPassword ? 'Ocultar' : 'Mostrar'}
					actionPressed={showPassword}
					onaction={() => (showPassword = !showPassword)}
					required
					disabled={submitting}
				/>

				{#if error}
					<div id="login-error">
						<Alert tone="error">{error}</Alert>
					</div>
				{/if}

				<Button icon="arrow-right" type="submit" loading={submitting} disabled={submitting}>
					{submitting ? 'Ingresando…' : 'Ingresar'}
				</Button>
			</form>
		</Surface>
	</main>
{/if}
