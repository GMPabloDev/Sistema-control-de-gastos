<script lang="ts">
	import { page } from '$app/state';
	import { auth } from '$lib/auth/auth.svelte';
	import { Alert, AppBrand, AppIcon, Button } from '$lib/components/ui';
	import { moreNavigationItems, mobileNavigationItems, navigationItems } from './navigation';

	type Props = {
		signingOut: boolean;
		signOutError: string | null;
		onSignOut: () => void;
	};

	let { signingOut, signOutError, onSignOut }: Props = $props();
	let moreOpen = $state(false);
	let moreDialog = $state<HTMLDialogElement | null>(null);
	let moreTrigger = $state<HTMLButtonElement | null>(null);

	$effect(() => {
		if (!moreDialog) return;

		if (moreOpen) {
			if (!moreDialog.open) {
				moreDialog.showModal();
				queueMicrotask(() => {
					moreDialog?.querySelector<HTMLElement>('[data-dialog-close]')?.focus();
				});
			}
			return;
		}

		if (moreDialog.open) moreDialog.close();
	});

	function isActive(href: string) {
		return page.url.pathname === href;
	}

	function openMore(event: MouseEvent) {
		moreTrigger = event.currentTarget as HTMLButtonElement;
		moreOpen = true;
	}

	function closeMore() {
		moreOpen = false;
	}

	function handleDialogCancel(event: Event) {
		event.preventDefault();
		closeMore();
	}

	function handleDialogClose() {
		moreOpen = false;
		const trigger = moreTrigger;
		queueMicrotask(() => trigger?.focus());
	}

	function handleDialogClick(event: MouseEvent) {
		if (event.target === moreDialog) closeMore();
	}
</script>

<a class="skip-link" href="#main-content">Saltar al contenido</a>

<aside class="app-sidebar" aria-label="Navegación principal">
	<div class="app-sidebar-top">
		<AppBrand />
		<nav class="app-sidebar-nav">
			{#each navigationItems as item}
				<a
					class:active={isActive(item.href)}
					class="app-nav-link"
					href={item.href}
					aria-current={isActive(item.href) ? 'page' : undefined}
				>
					<AppIcon name={item.icon} />
					<span>{item.label}</span>
				</a>
			{/each}
		</nav>
	</div>

	<div class="app-sidebar-account">
		{#if signOutError}
			<Alert tone="error">{signOutError}</Alert>
		{/if}
		<p class="app-account-label">Sesión activa</p>
		<p class="user-email">{auth.state.user?.email}</p>
		<Button icon="logout" variant="ghost" loading={signingOut} onclick={onSignOut}>
			{signingOut ? 'Cerrando sesión…' : 'Cerrar sesión'}
		</Button>
	</div>
</aside>

<nav class="app-bottom-nav" aria-label="Navegación principal">
	{#each mobileNavigationItems as item}
		<a
			class:active={isActive(item.href)}
			class="app-bottom-link"
			href={item.href}
			aria-current={isActive(item.href) ? 'page' : undefined}
		>
			<AppIcon name={item.icon} size="sm" />
			<span>{item.label}</span>
		</a>
	{/each}
		<button
			class:active={moreOpen || moreNavigationItems.some((item) => isActive(item.href))}
		class="app-bottom-link"
		type="button"
		aria-controls="more-menu"
		aria-expanded={moreOpen}
			onclick={openMore}
		>
		<AppIcon name="more" size="sm" />
		<span>Más</span>
	</button>
</nav>

<dialog
	bind:this={moreDialog}
	class="app-more-dialog"
	id="more-menu"
	aria-labelledby="more-menu-title"
	oncancel={handleDialogCancel}
	onclose={handleDialogClose}
	onclick={handleDialogClick}
>
	<div class="app-more-dialog-content">
		<div class="app-more-dialog-heading">
			<div>
				<p class="eyebrow">Navegación</p>
				<h2 id="more-menu-title">Más</h2>
			</div>
			<button data-dialog-close class="app-dialog-close" type="button" onclick={closeMore}>
				<AppIcon name="close" size="sm" />
				<span>Cerrar</span>
			</button>
		</div>

		<nav class="app-more-nav" aria-label="Más opciones">
			{#each moreNavigationItems as item}
				<a
					class:active={isActive(item.href)}
					class="app-nav-link"
					href={item.href}
					aria-current={isActive(item.href) ? 'page' : undefined}
					onclick={closeMore}
				>
					<AppIcon name={item.icon} />
					<span>{item.label}</span>
				</a>
			{/each}
		</nav>

		<div class="app-more-account">
			<p class="app-account-label">Sesión activa</p>
			<p class="user-email">{auth.state.user?.email}</p>
			<Button icon="logout" variant="secondary" loading={signingOut} onclick={onSignOut}>
				{signingOut ? 'Cerrando sesión…' : 'Cerrar sesión'}
			</Button>
			{#if signOutError}
				<Alert tone="error">{signOutError}</Alert>
			{/if}
		</div>
	</div>
</dialog>
