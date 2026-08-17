<script lang="ts">
	import { goto } from '$app/navigation';
	import { onMount } from 'svelte';
	import { auth } from '$lib/auth/auth.svelte';
	import { createAccount, listAccounts } from '$lib/accounts/account-service';
	import {
		accountTypes,
		currencies,
		type Account,
		type AccountInput,
		type Currency
	} from '$lib/accounts/types';

	let accounts = $state<Account[]>([]);
	let loading = $state(true);
	let loadError = $state<string | null>(null);
	let formError = $state<string | null>(null);
	let submitting = $state(false);
	let signingOut = $state(false);
	let form = $state<AccountInput>({
		name: '',
		type: 'cash',
		currency: 'PEN',
		openingBalance: '0.00'
	});

	let activeAccounts = $derived(accounts.filter((account) => !account.is_archived));
	let archivedAccounts = $derived(accounts.filter((account) => account.is_archived));

	onMount(() => {
		void loadAccounts();
	});

	async function loadAccounts() {
		loading = true;
		loadError = null;

		const result = await listAccounts();
		if (result.error) {
			loadError = result.error;
			accounts = [];
		} else {
			accounts = result.data ?? [];
		}

		loading = false;
	}

	async function handleCreate(event: SubmitEvent) {
		event.preventDefault();
		if (submitting) return;

		submitting = true;
		formError = null;

		const result = await createAccount(form);
		if (result.error) {
			formError = result.error;
		} else if (result.data) {
			accounts = [...accounts, result.data].sort(compareAccounts);
			resetForm();
		}

		submitting = false;
	}

	function resetForm() {
		form.name = '';
		form.type = 'cash';
		form.currency = 'PEN';
		form.openingBalance = '0.00';
	}

	function compareAccounts(left: Account, right: Account) {
		if (left.is_archived !== right.is_archived) return left.is_archived ? 1 : -1;
		return left.name.localeCompare(right.name);
	}

	function formatBalance(value: string) {
		const [whole, decimals = ''] = value.split('.');
		return `${whole}.${decimals.padEnd(2, '0')}`;
	}

	function handleCurrencyChange(event: Event) {
		form.currency = (event.currentTarget as HTMLSelectElement).value as Currency;
	}

	async function handleSignOut() {
		signingOut = true;
		const error = await auth.signOut();

		if (!error) {
			await goto('/login', { replaceState: true });
			return;
		}

		signingOut = false;
		loadError = error;
	}
</script>

<svelte:head>
	<title>Cuentas | CashPT</title>
</svelte:head>

<main class="accounts-page">
	<header class="accounts-header">
		<div>
			<p class="eyebrow">CashPT</p>
			<h1>Mis cuentas</h1>
			<p class="muted-text">Administrá tus fondos y consultá el saldo inicial de cada cuenta.</p>
		</div>

		<div class="account-row">
			<span class="user-email">{auth.state.user?.email}</span>
			<button class="secondary-button" type="button" disabled={signingOut} onclick={handleSignOut}>
				{signingOut ? 'Cerrando sesión…' : 'Cerrar sesión'}
			</button>
		</div>
	</header>

	<div class="accounts-content">
		<section class="accounts-panel" aria-labelledby="create-account-title">
			<div class="section-heading">
				<h2 id="create-account-title">Nueva cuenta</h2>
				<p class="muted-text">El saldo inicial debe ser mayor o igual a cero.</p>
			</div>

			<form class="account-form" onsubmit={handleCreate}>
				<div class="form-field">
					<label for="account-name">Nombre</label>
					<input id="account-name" bind:value={form.name} autocomplete="off" />
				</div>

				<div class="form-grid">
					<div class="form-field">
						<label for="account-type">Tipo</label>
						<select id="account-type" bind:value={form.type}>
							{#each accountTypes as type}
								<option value={type}>{type === 'cash' ? 'Efectivo' : 'Banco'}</option>
							{/each}
						</select>
					</div>

					<div class="form-field">
						<label for="account-currency">Moneda</label>
						<select id="account-currency" value={form.currency} onchange={handleCurrencyChange}>
							{#each currencies as currency}
								<option value={currency}>{currency}</option>
							{/each}
						</select>
					</div>
				</div>

				<div class="form-field">
					<label for="opening-balance">Saldo inicial</label>
					<input
						id="opening-balance"
						bind:value={form.openingBalance}
						inputmode="decimal"
						placeholder="0.00"
					autocomplete="off"
				/>
				</div>

				{#if formError}
					<p class="error-message" role="alert">{formError}</p>
				{/if}

				<div class="form-actions">
					<button class="primary-button" type="submit" disabled={submitting}>
						{submitting ? 'Creando cuenta…' : 'Crear cuenta'}
					</button>
				</div>
			</form>
		</section>

		<section class="accounts-panel" aria-labelledby="accounts-title">
			<div class="section-heading">
				<h2 id="accounts-title">Cuentas</h2>
				<p class="muted-text">Tus cuentas se almacenan de forma segura y separadas por moneda.</p>
			</div>

			{#if loading}
				<p class="page-state" aria-live="polite">Cargando cuentas…</p>
			{:else if loadError}
				<div class="state-block">
					<p class="error-message" role="alert">{loadError}</p>
					<button class="secondary-button" type="button" onclick={() => void loadAccounts()}>
						Reintentar
					</button>
				</div>
			{:else}
				<div class="account-groups">
					<section class="account-group" aria-labelledby="active-accounts-title">
						<div class="group-heading">
							<h3 id="active-accounts-title">Activas</h3>
							<span>{activeAccounts.length}</span>
						</div>

						{#if activeAccounts.length === 0}
							<p class="empty-state">Todavía no tenés cuentas activas.</p>
						{:else}
							<ul class="account-list">
								{#each activeAccounts as account (account.id)}
									<li class="account-card">
										<div>
											<strong>{account.name}</strong>
											<span class="account-type">{account.type === 'cash' ? 'Efectivo' : 'Banco'}</span>
										</div>
										<span class="account-balance">{account.currency} {formatBalance(account.opening_balance)}</span>
									</li>
								{/each}
							</ul>
						{/if}
					</section>

					<section class="account-group" aria-labelledby="archived-accounts-title">
						<div class="group-heading">
							<h3 id="archived-accounts-title">Archivadas</h3>
							<span>{archivedAccounts.length}</span>
						</div>

						{#if archivedAccounts.length === 0}
							<p class="empty-state">No tenés cuentas archivadas.</p>
						{:else}
							<ul class="account-list">
								{#each archivedAccounts as account (account.id)}
									<li class="account-card is-archived">
										<div>
											<strong>{account.name}</strong>
											<span class="account-type">{account.type === 'cash' ? 'Efectivo' : 'Banco'}</span>
										</div>
										<span class="account-balance">{account.currency} {formatBalance(account.opening_balance)}</span>
									</li>
								{/each}
							</ul>
						{/if}
					</section>
				</div>
			{/if}
		</section>
	</div>
</main>
