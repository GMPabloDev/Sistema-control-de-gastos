<script lang="ts">
	import type { Currency } from '$lib/accounts/types';
	import type { UpcomingSubscription } from '$lib/subscriptions/types';

	type Props = {
		error: string | null;
		items: UpcomingSubscription[];
		loading: boolean;
		onRetry: () => void;
	};
	type SubscriptionTotal = { amountCents: bigint; count: number };

	let { error, items, loading, onRetry }: Props = $props();

	let upcomingItems = $derived(items.filter((item) => item.status === 'upcoming'));
	let failedItems = $derived(items.filter((item) => item.status === 'failed'));
	let totals = $derived.by(() => {
		const totalsByCurrency: Partial<Record<Currency, SubscriptionTotal>> = {};

		for (const item of upcomingItems) {
			const current = totalsByCurrency[item.currency] ?? { amountCents: 0n, count: 0 };
			totalsByCurrency[item.currency] = {
				amountCents: current.amountCents + parseAmountCents(item.amount),
				count: current.count + 1
			};
		}

		return (Object.entries(totalsByCurrency) as [Currency, SubscriptionTotal][]).sort(
			([currencyA], [currencyB]) => currencyA.localeCompare(currencyB)
		);
	});

	function formatAmount(amount: string | number, currency: Currency) {
		return new Intl.NumberFormat('es-PE', {
			style: 'currency',
			currency,
			minimumFractionDigits: 2,
			maximumFractionDigits: 2
		}).format(Number(amount));
	}

	function formatTotal(amountCents: bigint, currency: Currency) {
		return formatAmount((Number(amountCents) / 100).toFixed(2), currency);
	}

	function parseAmountCents(amount: string) {
		const [whole, decimals = '00'] = amount.split('.');
		return BigInt(whole) * 100n + BigInt(decimals.padEnd(2, '0').slice(0, 2));
	}

	function formatDate(value: string) {
		return new Intl.DateTimeFormat('es-PE', {
			day: '2-digit',
			month: 'short',
			timeZone: 'America/Lima'
		}).format(new Date(`${value}T00:00:00-05:00`));
	}

	function statusLabel(item: UpcomingSubscription) {
		return item.status === 'failed' ? 'Fallido' : 'Próximo';
	}
</script>

<section class="upcoming-subscriptions" aria-labelledby="upcoming-subscriptions-title">
	<header class="upcoming-subscriptions__header">
		<div>
			<p class="eyebrow">Planificación</p>
			<h2 id="upcoming-subscriptions-title">Próximos cobros</h2>
			<p class="muted-text">Suscripciones previstas para los próximos 30 días.</p>
		</div>
		<a class="secondary-button compact-button" href="/subscriptions">Ver suscripciones</a>
	</header>

	{#if loading}
		<p class="page-state" aria-live="polite">Cargando próximos cobros…</p>
	{:else if error}
		<div class="state-block">
			<p class="error-message" role="alert">{error}</p>
			<button class="secondary-button" type="button" onclick={onRetry}>Reintentar próximos cobros</button>
		</div>
	{:else if items.length === 0}
		<p class="empty-state">No hay cobros próximos ni fallos pendientes.</p>
	{:else}
		{#if totals.length > 0}
			<div class="upcoming-subscriptions__totals" aria-label="Totales estimados por moneda">
				{#each totals as [currency, total]}
					<div class="upcoming-subscriptions__total">
						<span>{currency} · {total.count} cobro{total.count === 1 ? '' : 's'}</span>
						<strong>{formatTotal(total.amountCents, currency)}</strong>
					</div>
				{/each}
			</div>
		{/if}

		{#if upcomingItems.length > 0}
			<div class="upcoming-subscriptions__group">
				<h3>Próximos</h3>
				<ul class="upcoming-subscriptions__list">
					{#each upcomingItems as item (`upcoming-${item.subscription_id}-${item.due_on}`)}
						<li class="upcoming-subscriptions__item">
							<div>
								<strong>{item.name}</strong>
								<span>{item.account_name} · {item.currency}</span>
							</div>
							<div class="upcoming-subscriptions__amount">
								<strong>{formatAmount(item.amount, item.currency)}</strong>
								<time datetime={item.due_on}>Vence {formatDate(item.due_on)}</time>
							</div>
						</li>
					{/each}
				</ul>
			</div>
		{/if}

		{#if failedItems.length > 0}
			<div class="upcoming-subscriptions__group upcoming-subscriptions__group--failed">
				<div class="upcoming-subscriptions__group-heading">
					<div>
						<h3>Requieren atención</h3>
						<p>Hay períodos que no pudieron generar su movimiento.</p>
					</div>
					<span class="upcoming-subscriptions__count">{failedItems.length}</span>
				</div>
				<ul class="upcoming-subscriptions__list">
					{#each failedItems as item (`failed-${item.period_id ?? item.subscription_id}-${item.due_on}`)}
						<li class="upcoming-subscriptions__item upcoming-subscriptions__item--failed">
							<div>
								<strong>{item.name}</strong>
								<span>{statusLabel(item)} · {item.account_name} · {item.currency}</span>
							</div>
							<div class="upcoming-subscriptions__amount">
								<strong>{formatAmount(item.amount, item.currency)}</strong>
								<time datetime={item.due_on}>{formatDate(item.due_on)}</time>
							</div>
						</li>
					{/each}
				</ul>
				<a class="secondary-button compact-button upcoming-subscriptions__action" href="/subscriptions">Gestionar fallos</a>
			</div>
		{/if}
	{/if}
</section>

<style>
	.upcoming-subscriptions {
		display: grid;
		gap: var(--space-5);
		padding: var(--space-6);
		border: 1px solid var(--color-border);
		border-radius: var(--radius-lg);
		color: var(--color-text);
		background: var(--color-surface);
		box-shadow: 0 1.25rem 3rem rgb(0 0 0 / 18%);
	}

	.upcoming-subscriptions__header,
	.upcoming-subscriptions__group-heading,
	.upcoming-subscriptions__item,
	.upcoming-subscriptions__total {
		display: flex;
		align-items: flex-start;
		justify-content: space-between;
		gap: var(--space-4);
	}

	.upcoming-subscriptions__header h2,
	.upcoming-subscriptions__header p,
	.upcoming-subscriptions__group h3,
	.upcoming-subscriptions__group-heading p,
	.upcoming-subscriptions__total span,
	.upcoming-subscriptions__item span,
	.upcoming-subscriptions__item time {
		margin: 0;
	}

	.upcoming-subscriptions__header h2 {
		font-size: 1.35rem;
	}

	.upcoming-subscriptions__header .muted-text {
		margin-top: 0.35rem;
	}

	.upcoming-subscriptions__totals {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(12rem, 1fr));
		gap: var(--space-3);
	}

	.upcoming-subscriptions__total {
		align-items: baseline;
		padding: var(--space-3) var(--space-4);
		border-left: 3px solid var(--color-accent);
		background: var(--color-surface-raised);
	}

	.upcoming-subscriptions__total span,
	.upcoming-subscriptions__item span,
	.upcoming-subscriptions__item time,
	.upcoming-subscriptions__group-heading p {
		color: var(--color-text-muted);
		font-size: 0.82rem;
	}

	.upcoming-subscriptions__group {
		display: grid;
		gap: var(--space-3);
	}

	.upcoming-subscriptions__group h3 {
		font-size: 1rem;
	}

	.upcoming-subscriptions__group-heading {
		align-items: center;
	}

	.upcoming-subscriptions__group-heading p {
		margin-top: 0.25rem;
	}

	.upcoming-subscriptions__count {
		min-width: 1.75rem;
		padding: 0.25rem 0.5rem;
		border: 1px solid rgb(223 140 125 / 55%);
		border-radius: 999px;
		color: var(--color-expense);
		font-size: 0.8rem;
		font-weight: 800;
		text-align: center;
	}

	.upcoming-subscriptions__list {
		display: grid;
		gap: var(--space-2);
		margin: 0;
		padding: 0;
		list-style: none;
	}

	.upcoming-subscriptions__item {
		align-items: center;
		padding: var(--space-3) 0;
		border-bottom: 1px solid var(--color-border);
	}

	.upcoming-subscriptions__item:last-child {
		border-bottom: 0;
	}

	.upcoming-subscriptions__item > div:first-child {
		display: grid;
		gap: 0.25rem;
		min-width: 0;
	}

	.upcoming-subscriptions__item strong {
		overflow-wrap: anywhere;
	}

	.upcoming-subscriptions__amount {
		display: grid;
		flex-shrink: 0;
		gap: 0.25rem;
		text-align: right;
	}

	.upcoming-subscriptions__amount strong {
		color: var(--color-accent-strong);
	}

	.upcoming-subscriptions__item--failed .upcoming-subscriptions__amount strong {
		color: var(--color-expense);
	}

	.upcoming-subscriptions__action {
		justify-self: start;
	}

	@media (max-width: 40rem) {
		.upcoming-subscriptions__header,
		.upcoming-subscriptions__item {
			align-items: stretch;
			flex-direction: column;
		}

		.upcoming-subscriptions__header .secondary-button {
			justify-self: start;
		}

		.upcoming-subscriptions__amount {
			text-align: left;
		}
	}
</style>
