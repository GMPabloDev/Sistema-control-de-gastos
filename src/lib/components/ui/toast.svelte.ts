export type ToastMessage = {
	id: string;
	message: string;
	kind: 'success';
	timeoutMs: 5000;
};

let messages = $state<ToastMessage[]>([]);
let nextId = 0;

function dismiss(id: string) {
	messages = messages.filter((message) => message.id !== id);
}

function success(message: string) {
	const toast: ToastMessage = {
		id: `toast-${nextId++}`,
		message,
		kind: 'success',
		timeoutMs: 5000
	};

	messages = [...messages, toast];
	setTimeout(() => dismiss(toast.id), toast.timeoutMs);

	return toast.id;
}

export const toast = {
	get messages() {
		return messages;
	},
	dismiss,
	success
};
