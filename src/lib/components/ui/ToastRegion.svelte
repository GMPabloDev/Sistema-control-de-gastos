<script lang="ts">
	import { toast } from './toast.svelte';

	function dismiss(id: string) {
		toast.dismiss(id);
	}
</script>

{#if toast.messages.length > 0}
	<section class="ui-toast-region" aria-label="Avisos" aria-live="polite">
		{#each toast.messages as message (message.id)}
			<div class="ui-toast" role="status">
				<span>{message.message}</span>
				<button type="button" aria-label="Cerrar aviso" onclick={() => dismiss(message.id)}>×</button>
			</div>
		{/each}
	</section>
{/if}

<style>
	.ui-toast-region {
		position: fixed;
		top: var(--space-4);
		right: var(--space-4);
		z-index: 20;
		display: grid;
		gap: var(--space-2);
		width: min(calc(100% - 2rem), 24rem);
		pointer-events: none;
	}

	.ui-toast {
		position: relative;
		display: flex;
		align-items: flex-start;
		justify-content: space-between;
		gap: var(--space-3);
		padding: var(--space-3) var(--space-3) var(--space-3) var(--space-4);
		border: 1px solid var(--color-status-success-border);
		border-radius: var(--radius-md);
		color: var(--color-text);
		background: var(--color-status-success-surface);
		box-shadow: 0 1rem 2.5rem rgb(0 0 0 / 30%);
		pointer-events: auto;
	}

	.ui-toast::before {
		content: '';
		position: absolute;
		width: 0.2rem;
		align-self: stretch;
		margin-left: calc(var(--space-4) * -1);
		border-radius: 999px;
		background: var(--color-status-success);
	}

	.ui-toast button {
		display: grid;
		place-items: center;
		flex: 0 0 auto;
		height: var(--touch-target-min);
		width: var(--touch-target-min);
		margin-top: -0.4rem;
		margin-right: -0.4rem;
		border: 0;
		border-radius: var(--radius-sm);
		color: var(--color-text-muted);
		background: transparent;
		font: inherit;
		font-size: 1.25rem;
		line-height: 1;
	}

	.ui-toast button:hover {
		color: var(--color-text);
		background: rgb(255 255 255 / 6%);
	}

	@media (max-width: 30rem) {
		.ui-toast-region {
			top: var(--space-3);
			right: var(--space-3);
			left: var(--space-3);
			width: auto;
		}
	}
</style>
