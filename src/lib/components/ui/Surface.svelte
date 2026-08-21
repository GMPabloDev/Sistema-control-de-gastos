<script lang="ts">
	import type { Snippet } from 'svelte';

	type SurfaceElement = 'div' | 'section' | 'article' | 'aside' | 'main';
	type SurfaceVariant = 'default' | 'raised';
	type SurfaceTone = 'neutral' | 'income' | 'expense';

	type Props = {
		children: Snippet;
		as?: SurfaceElement;
		variant?: SurfaceVariant;
		tone?: SurfaceTone;
		class?: string;
		id?: string;
		role?: string;
		'aria-labelledby'?: string;
		'aria-describedby'?: string;
	};

	let {
		children,
		as = 'div',
		variant = 'default',
		tone = 'neutral',
		class: className = '',
		id,
		role,
		'aria-labelledby': labelledby,
		'aria-describedby': describedby
	}: Props = $props();
</script>

<svelte:element
	this={as}
	{id}
	{role}
	aria-labelledby={labelledby}
	aria-describedby={describedby}
	class={`ui-surface ui-surface--${variant} ui-surface--tone-${tone} ${className}`}
>
	{@render children()}
</svelte:element>

<style>
	.ui-surface {
		border: 1px solid var(--color-border);
		border-radius: var(--radius-lg);
		background: var(--color-surface);
	}

	.ui-surface--default {
		box-shadow: 0 1.25rem 3rem rgb(0 0 0 / 18%);
	}

	.ui-surface--raised {
		background: var(--color-surface-raised);
		box-shadow: 0 1.5rem 3.5rem rgb(0 0 0 / 28%);
	}

	.ui-surface--tone-income {
		border-color: var(--color-income-border);
		background: var(--color-income-surface);
	}

	.ui-surface--tone-expense {
		border-color: var(--color-expense-border);
		background: var(--color-expense-surface);
	}
</style>
