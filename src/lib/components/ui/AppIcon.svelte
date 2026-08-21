<script lang="ts">
	export type AppIconName =
		| 'home'
		| 'movement'
		| 'transfer'
		| 'report'
		| 'budget'
		| 'category'
		| 'payment-channel'
		| 'subscription'
		| 'add'
		| 'save'
		| 'edit'
		| 'refresh'
		| 'close'
		| 'trash'
		| 'archive'
		| 'check'
		| 'arrow-right'
		| 'logout'
		| 'more'
		| 'income'
		| 'expense';

	type Props = {
		name: AppIconName;
		label?: string;
		size?: 'sm' | 'md' | 'lg';
	};

	let { name, label, size = 'md' }: Props = $props();
</script>

<svg
	class={`ui-icon ui-icon--${size}`}
	viewBox="0 0 24 24"
	fill="none"
	stroke="currentColor"
	stroke-linecap="round"
	stroke-linejoin="round"
	stroke-width="1.8"
	aria-hidden={label ? undefined : 'true'}
	aria-label={label}
	role={label ? 'img' : undefined}
>
	{#if name === 'home'}
		<path d="m3.5 10.5 8.5-7 8.5 7" />
		<path d="M5.5 9.5v10h13v-10M9.5 19.5v-5h5v5" />
	{:else if name === 'movement'}
		<path d="M4 7h13" />
		<path d="m13.5 3.5 3.5 3.5-3.5 3.5" />
		<path d="M20 17H7" />
		<path d="m10.5 13.5-3.5 3.5 3.5 3.5" />
	{:else if name === 'transfer'}
		<path d="M4 8h14" />
		<path d="m14.5 4.5 3.5 3.5-3.5 3.5" />
		<path d="M20 16H6" />
		<path d="m9.5 12.5-3.5 3.5 3.5 3.5" />
	{:else if name === 'report'}
		<path d="M4 19.5h16" />
		<path d="M6.5 17V10M12 17V6M17.5 17v-4" />
	{:else if name === 'budget'}
		<path d="M4 8.5h16v10H4z" />
		<path d="M7 8.5V6.75A1.75 1.75 0 0 1 8.75 5h6.5A1.75 1.75 0 0 1 17 6.75V8.5" />
		<path d="M4 12h16M10 12v2h4v-2" />
	{:else if name === 'category'}
		<circle cx="8" cy="8" r="2.5" />
		<circle cx="16" cy="8" r="2.5" />
		<circle cx="8" cy="16" r="2.5" />
		<circle cx="16" cy="16" r="2.5" />
	{:else if name === 'payment-channel'}
		<rect x="3.5" y="5.5" width="17" height="13" rx="2" />
		<path d="M3.5 10h17M7 14.5h3" />
	{:else if name === 'subscription'}
		<rect x="4" y="5" width="16" height="14" rx="2" />
		<path d="M8 3.5v3M16 3.5v3M4 9h16M8 13h3M8 16h5" />
	{:else if name === 'add'}
		<path d="M12 5v14M5 12h14" />
	{:else if name === 'save'}
		<path d="M5 4h11l3 3v13H5z" />
		<path d="M8 4v5h7V4M8 20v-6h8v6" />
	{:else if name === 'edit'}
		<path d="m5 16-.75 3.75L8 19l10.5-10.5a2.12 2.12 0 0 0-3-3z" />
		<path d="m13.5 7.5 3 3" />
	{:else if name === 'refresh'}
		<path d="M20 11a8 8 0 0 0-14.5-4.5L4 8" />
		<path d="M4 4v4h4M4 13a8 8 0 0 0 14.5 4.5L20 16" />
		<path d="M20 20v-4h-4" />
	{:else if name === 'close'}
		<path d="m6 6 12 12M18 6 6 18" />
	{:else if name === 'trash'}
		<path d="M4 7h16M10 11v5M14 11v5M6 7l1 13h10l1-13M9 7V4h6v3" />
	{:else if name === 'archive'}
		<path d="M4 7h16v13H4zM3 4h18v3H3zM9 12h6" />
	{:else if name === 'check'}
		<path d="m5 12 4 4L19 6" />
	{:else if name === 'arrow-right'}
		<path d="M5 12h14M13 6l6 6-6 6" />
	{:else if name === 'logout'}
		<path d="M10 5H5v14h5M14 8l4 4-4 4M18 12H9" />
	{:else if name === 'more'}
		<circle cx="5" cy="12" r="1" fill="currentColor" />
		<circle cx="12" cy="12" r="1" fill="currentColor" />
		<circle cx="19" cy="12" r="1" fill="currentColor" />
	{:else if name === 'income'}
		<path d="M12 19V5M6 11l6-6 6 6" />
	{:else if name === 'expense'}
		<path d="M12 5v14M6 13l6 6 6-6" />
	{/if}
</svg>

<style>
	.ui-icon {
		display: block;
		flex: 0 0 auto;
	}

	.ui-icon--sm {
		height: 1rem;
		width: 1rem;
	}

	.ui-icon--md {
		height: 1.25rem;
		width: 1.25rem;
	}

	.ui-icon--lg {
		height: 1.5rem;
		width: 1.5rem;
	}
</style>
