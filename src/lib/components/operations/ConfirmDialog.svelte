<script lang="ts">
	import Button from '$lib/components/ui/Button.svelte';

	type Props = {
		open?: boolean;
		title: string;
		description: string;
	confirmLabel: string;
	eyebrow?: string;
	confirmingLabel?: string;
	cancelLabel?: string;
		confirming?: boolean;
		id?: string;
		onconfirm?: () => void | Promise<void>;
		onclose?: () => void;
	};

	let {
		open = $bindable(false),
		title,
		description,
		confirmLabel,
		eyebrow = 'Confirmar eliminación',
		confirmingLabel = 'Procesando…',
		cancelLabel = 'Cancelar',
		confirming = false,
		id = 'confirm-dialog',
		onconfirm,
		onclose
	}: Props = $props();

	let dialog = $state<HTMLDialogElement | null>(null);
	let returnFocusTarget = $state<HTMLElement | null>(null);

	const titleId = $derived(`${id}-title`);
	const descriptionId = $derived(`${id}-description`);

	$effect(() => {
		if (!dialog) return;

		if (open && !dialog.open) {
			returnFocusTarget = document.activeElement instanceof HTMLElement ? document.activeElement : null;
			dialog.showModal();
		} else if (!open && dialog.open) {
			dialog.close();
		}
	});

	function closeDialog() {
		if (confirming) return;
		open = false;
	}

	function handleCancel(event: Event) {
		event.preventDefault();
		closeDialog();
	}

	function handleDialogClick(event: MouseEvent) {
		if (event.target === event.currentTarget) closeDialog();
	}

	function handleConfirm(event: MouseEvent) {
		event.preventDefault();
		if (!confirming) void onconfirm?.();
	}

	function handleClose() {
		open = false;
		onclose?.();

		const target = returnFocusTarget;
		returnFocusTarget = null;
		if (target?.isConnected) queueMicrotask(() => target.focus());
	}
</script>

<dialog
	bind:this={dialog}
	id={id}
	class="confirm-dialog"
	aria-labelledby={titleId}
	aria-describedby={descriptionId}
	oncancel={handleCancel}
	onclick={handleDialogClick}
	onclose={handleClose}
>
	<form method="dialog" class="confirm-dialog-content">
		<div>
			<p class="eyebrow">{eyebrow}</p>
			<h2 id={titleId}>{title}</h2>
			<p id={descriptionId} class="muted-text">{description}</p>
		</div>

		<div class="confirm-dialog-actions">
			<Button icon="close" variant="secondary" type="button" onclick={closeDialog} disabled={confirming}>
				{cancelLabel}
			</Button>
			<Button icon="trash" variant="secondary" class="danger-button" type="button" onclick={handleConfirm} loading={confirming}>
				{confirming ? confirmingLabel : confirmLabel}
			</Button>
		</div>
	</form>
</dialog>

<style>
	.confirm-dialog {
		width: min(calc(100% - 2rem), 32rem);
		padding: 0;
		border: 1px solid var(--color-border);
		border-radius: var(--radius-lg);
		color: var(--color-text);
		background: var(--color-surface);
		box-shadow: 0 1.5rem 4rem rgb(0 0 0 / 42%);
	}

	.confirm-dialog::backdrop {
		background: rgb(0 0 0 / 68%);
	}

	.confirm-dialog-content {
		display: grid;
		gap: var(--space-6);
		padding: var(--space-6);
	}

	.confirm-dialog-content h2 {
		margin: 0;
		font-size: 1.35rem;
	}

	.confirm-dialog-content .muted-text {
		margin-top: var(--space-3);
	}

	.confirm-dialog-actions {
		display: flex;
		justify-content: flex-end;
		gap: var(--space-3);
		flex-wrap: wrap;
	}

	@media (max-width: 30rem) {
		.confirm-dialog-actions > :global(.ui-button) {
			flex: 1 1 100%;
		}
	}
</style>
