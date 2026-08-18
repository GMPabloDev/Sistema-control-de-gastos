<script lang="ts">
	import { currencies as defaultCurrencies, type Currency } from '$lib/accounts/types';

	type Props = {
		id: string;
		label?: string;
		options?: readonly Currency[];
		value?: Currency | null;
	};

	let {
		id,
		label = 'Moneda',
		options = defaultCurrencies,
		value = $bindable<Currency | null>(null)
	}: Props = $props();
</script>

<div class="report-currency-selector">
	<label for={id}>{label}</label>
	<select {id} bind:value aria-label={label}>
		{#each options as currency}
			<option value={currency}>{currency}</option>
		{/each}
	</select>
</div>

<style>
	.report-currency-selector {
		display: grid;
		gap: var(--space-2);
		min-width: 8rem;
	}

	.report-currency-selector label {
		color: var(--color-text-muted);
		font-size: 0.8rem;
		font-weight: 700;
	}

	.report-currency-selector select {
		min-height: var(--touch-target-min);
		padding: var(--space-2) var(--space-3);
		border: 1px solid var(--color-border);
		border-radius: var(--radius-sm);
		color: var(--color-text);
		background: var(--color-surface-raised);
		font-weight: 700;
	}
</style>
