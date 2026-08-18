<script lang="ts">
	import { onMount } from 'svelte';
	import favicon from '$lib/assets/favicon.svg';
	import { auth } from '$lib/auth/auth.svelte';
	import { ToastRegion } from '$lib/components/ui';
	import './layout.css';

	let { children } = $props();

	onMount(() => {
		void auth.initialize();

		return () => auth.destroy();
	});
</script>

<svelte:head>
	<link rel="icon" href={favicon} />
</svelte:head>

{@render children()}

<ToastRegion />
