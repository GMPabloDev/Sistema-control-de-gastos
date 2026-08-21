<script lang="ts">
	import type { Currency } from '$lib/accounts/types';
	import type { BudgetProgress } from '$lib/budgets/types';

	type Props = {
		currency: Currency;
		description?: string;
		emptyLabel?: string;
		items: BudgetProgress[];
		title: string;
	};

	let {
		currency,
		description,
		emptyLabel = 'No hay presupuestos para esta moneda.',
		items,
		title
	}: Props = $props();

	const headingId = $derived(`budget-progress-${title.replaceAll(' ', '-').toLowerCase()}`);

	function formatAmount(value: string) {
		const [whole, decimals = ''] = value.split('.');
		return `${currency} ${whole}.${decimals.padEnd(2, '0')}`;
	}

	function statusLabel(item: BudgetProgress) {
		if (item.status === 'available') return 'Disponible';
		if (item.status === 'exhausted') return 'Agotado';
		if (item.status === 'exceeded') return 'Excedido';
		return 'Cobertura incompleta';
	}

	function statusAmount(item: BudgetProgress) {
		if (!item.coverageComplete) return 'No disponible';
		if (item.status === 'exceeded') return formatAmount(item.excessAmount ?? '0.00');
		return formatAmount(item.remainingAmount ?? '0.00');
	}

	function progressWidth(item: BudgetProgress) {
		if (!item.coverageComplete || item.percentage === null) return 0;
		return Math.min(100, Math.max(0, Number(item.percentage)));
	}
</script>

<section class="budget-progress-list" aria-labelledby={headingId}>
	<header class="budget-progress-list__header">
		<div>
			<h3 id={headingId}>{title}</h3>
			{#if description}
				<p>{description}</p>
			{/if}
		</div>
		<span class="budget-progress-list__currency">{currency}</span>
	</header>

	{#if items.length === 0}
		<p class="budget-progress-list__empty">{emptyLabel}</p>
	{:else}
		<ul class="budget-progress-list__items">
			{#each items as item (item.categoryId)}
				<li>
					<div class="budget-progress-list__heading">
						<strong>{item.categoryName}</strong>
						<span class={`budget-progress-list__status budget-progress-list__status--${item.status}`}>
							{statusLabel(item)}
						</span>
					</div>

					<dl class="budget-progress-list__metrics">
						<div>
							<dt>Presupuesto</dt>
							<dd>{formatAmount(item.budgetAmount)}</dd>
						</div>
						<div>
							<dt>Gastado</dt>
							<dd>{formatAmount(item.spentAmount)}</dd>
						</div>
						<div>
							<dt>{item.status === 'exceeded' ? 'Exceso' : 'Disponible'}</dt>
							<dd>{statusAmount(item)}</dd>
						</div>
					</dl>

					{#if item.coverageComplete}
						<div class="budget-progress-list__bar" role="progressbar" aria-label={`${item.categoryName}: ${item.percentage}% consumido`} aria-valuemin="0" aria-valuemax="100" aria-valuenow={progressWidth(item)}>
							<span class={`budget-progress-list__fill budget-progress-list__fill--${item.status}`} style={`width: ${progressWidth(item)}%`}></span>
						</div>
						<p class="budget-progress-list__percentage">{item.percentage}% consumido</p>
					{:else}
						<p class="budget-progress-list__coverage">Hay presupuesto en {item.budgetedMonths} de {item.periodMonths} meses; no se calcula un porcentaje global.</p>
					{/if}
				</li>
			{/each}
		</ul>
	{/if}
</section>

<style>
	.budget-progress-list {
		display: grid;
		gap: var(--space-4);
	}

	.budget-progress-list__header {
		display: flex;
		align-items: flex-start;
		justify-content: space-between;
		gap: var(--space-4);
	}

	.budget-progress-list__header h3,
	.budget-progress-list__header p,
	.budget-progress-list__empty,
	.budget-progress-list__percentage,
	.budget-progress-list__coverage {
		margin: 0;
	}

	.budget-progress-list__header h3 {
		color: var(--color-text);
		font-size: 1.1rem;
	}

	.budget-progress-list__header p {
		margin-top: var(--space-1);
		color: var(--color-text-muted);
		font-size: 0.85rem;
		line-height: 1.45;
	}

	.budget-progress-list__currency {
		padding: 0.3rem 0.55rem;
		border: 1px solid var(--color-accent-border);
		border-radius: 999px;
		color: var(--color-accent-strong);
		font-size: 0.8rem;
		font-weight: 800;
	}

	.budget-progress-list__empty {
		color: var(--color-text-muted);
	}

	.budget-progress-list__items {
		display: grid;
		gap: var(--space-4);
		margin: 0;
		padding: 0;
		list-style: none;
	}

	.budget-progress-list__items li {
		display: grid;
		gap: var(--space-2);
		padding-bottom: var(--space-4);
		border-bottom: 1px solid var(--color-border);
	}

	.budget-progress-list__items li:last-child {
		padding-bottom: 0;
		border-bottom: 0;
	}

	.budget-progress-list__heading,
	.budget-progress-list__metrics > div {
		display: flex;
		align-items: baseline;
		justify-content: space-between;
		gap: var(--space-3);
	}

	.budget-progress-list__heading strong {
		min-width: 0;
		overflow-wrap: anywhere;
		color: var(--color-text);
	}

	.budget-progress-list__status {
		flex: 0 0 auto;
		font-size: 0.78rem;
		font-weight: 800;
	}

	.budget-progress-list__status--available {
		color: var(--color-status-success);
	}

	.budget-progress-list__status--exhausted {
		color: var(--color-status-warning);
	}

	.budget-progress-list__status--incomplete {
		color: var(--color-status-info);
	}

	.budget-progress-list__status--exceeded {
		color: var(--color-status-error);
	}

	.budget-progress-list__metrics {
		display: grid;
		gap: var(--space-1);
		margin: 0;
	}

	.budget-progress-list__metrics dt {
		color: var(--color-text-muted);
		font-size: 0.78rem;
	}

	.budget-progress-list__metrics dd {
		margin: 0;
		color: var(--color-text);
		font-size: 0.85rem;
		font-variant-numeric: tabular-nums;
		text-align: right;
	}

	.budget-progress-list__metrics > div:nth-child(2) dd {
		color: var(--color-expense);
	}

	.budget-progress-list__bar {
		height: 0.55rem;
		overflow: hidden;
		border-radius: 999px;
		background: var(--color-border);
	}

	.budget-progress-list__fill {
		display: block;
		height: 100%;
		border-radius: inherit;
		background: var(--color-status-success);
		transition: width 180ms ease;
	}

	.budget-progress-list__fill--exhausted {
		background: var(--color-status-warning);
	}

	.budget-progress-list__fill--exceeded {
		background: var(--color-status-error);
	}

	.budget-progress-list__percentage,
	.budget-progress-list__coverage {
		color: var(--color-text-muted);
		font-size: 0.78rem;
		font-variant-numeric: tabular-nums;
		line-height: 1.45;
	}

	@media (max-width: 30rem) {
		.budget-progress-list__header {
			align-items: flex-start;
			flex-direction: column;
		}
	}
</style>
