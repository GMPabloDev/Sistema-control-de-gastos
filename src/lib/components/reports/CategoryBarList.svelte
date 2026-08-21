<script lang="ts">
	import type { Currency } from '$lib/accounts/types';
	import type { CategoryBarItem } from '$lib/reports/types';

	type Props = {
		currency: Currency;
		description?: string;
		emptyLabel?: string;
		items: CategoryBarItem[];
		title: string;
	};

	let {
		currency,
		description,
		emptyLabel = 'Sin categorías en este período.',
		items,
		title
	}: Props = $props();

	function formatAmount(value: string) {
		const negative = value.startsWith('-');
		const normalized = negative ? value.slice(1) : value;
		const [whole, decimals = ''] = normalized.split('.');
		return `${currency} ${negative ? '-' : ''}${whole}.${decimals.padEnd(2, '0')}`;
	}

	function shareWidth(value: string) {
		const numeric = Number(value.replace(',', '.'));
		if (!Number.isFinite(numeric)) return 0;
		return Math.min(100, Math.max(0, numeric));
	}
</script>

<section
	class={`report-category-list report-category-list--${items[0]?.metric ?? 'neutral'}`}
	aria-labelledby={`${title.replaceAll(' ', '-').toLowerCase()}-title`}
>
	<header>
		<h3 id={`${title.replaceAll(' ', '-').toLowerCase()}-title`}>{title}</h3>
		{#if description}
			<p>{description}</p>
		{/if}
	</header>

	{#if items.length === 0}
		<p class="report-category-list__empty">{emptyLabel}</p>
	{:else}
		<ol class="report-category-list__items">
			{#each items as item (item.categoryId)}
				<li>
					<div class="report-category-list__heading">
						<span class="report-category-list__rank" aria-label={`Posición ${item.rank}`}>{item.rank}</span>
						<span class="report-category-list__name">{item.categoryName}</span>
						<strong>{formatAmount(item.amount)}</strong>
					</div>
					<div class="report-category-list__bar" aria-hidden="true">
						<span style={`width: ${shareWidth(item.share)}%`}></span>
					</div>
					<p class="report-category-list__share">{item.share}% del total de {currency}</p>
				</li>
			{/each}
		</ol>
	{/if}
</section>

<style>
	.report-category-list {
		display: grid;
		gap: var(--space-4);
	}

	.report-category-list header h3,
	.report-category-list header p,
	.report-category-list__empty,
	.report-category-list__share {
		margin: 0;
	}

	.report-category-list header h3 {
		color: var(--color-text);
		font-size: 1rem;
	}

	.report-category-list header p {
		margin-top: var(--space-1);
		color: var(--color-text-muted);
		font-size: 0.85rem;
		line-height: 1.45;
	}

	.report-category-list__empty {
		color: var(--color-text-muted);
	}

	.report-category-list__items {
		display: grid;
		gap: var(--space-4);
		margin: 0;
		padding: 0;
		list-style: none;
	}

	.report-category-list__items li {
		display: grid;
		gap: var(--space-2);
	}

	.report-category-list__heading {
		display: grid;
		grid-template-columns: auto minmax(0, 1fr) auto;
		align-items: baseline;
		gap: var(--space-2);
	}

	.report-category-list__rank {
		display: grid;
		place-items: center;
		min-width: 1.5rem;
		color: var(--color-accent-strong);
		font-size: 0.8rem;
		font-variant-numeric: tabular-nums;
		font-weight: 700;
	}

	.report-category-list__name {
		min-width: 0;
		overflow-wrap: anywhere;
		color: var(--color-text);
	}

	.report-category-list__heading strong {
		color: var(--color-text);
		font-size: 0.85rem;
		font-variant-numeric: tabular-nums;
		text-align: right;
	}

	.report-category-list__bar {
		height: 0.5rem;
		overflow: hidden;
		border-radius: 999px;
		background: var(--color-border);
	}

	.report-category-list__bar span {
		display: block;
		height: 100%;
		border-radius: inherit;
		background: var(--color-accent);
	}

	.report-category-list--income .report-category-list__heading strong {
		color: var(--color-income);
	}

	.report-category-list--income .report-category-list__bar span {
		background: var(--color-income);
	}

	.report-category-list--expense .report-category-list__heading strong {
		color: var(--color-expense);
	}

	.report-category-list--expense .report-category-list__bar span {
		background: var(--color-expense);
	}

	.report-category-list__share {
		color: var(--color-text-muted);
		font-size: 0.75rem;
		font-variant-numeric: tabular-nums;
	}
</style>
