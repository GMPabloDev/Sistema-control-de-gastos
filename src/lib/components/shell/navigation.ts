import type { AppIconName } from '$lib/components/ui/AppIcon.svelte';

export type NavigationHref =
	| '/'
	| '/movements'
	| '/transfers'
	| '/reports'
	| '/budgets'
	| '/categories'
	| '/payment-channels'
	| '/subscriptions';

export type NavigationItem = {
	href: NavigationHref;
	label:
		| 'Inicio'
		| 'Movimientos'
		| 'Transferencias'
		| 'Reportes'
		| 'Presupuestos'
		| 'Categorías'
		| 'Canales de pago'
		| 'Suscripciones';
	icon: AppIconName;
	mobilePlacement: 'bar' | 'more';
};

export const navigationItems = [
	{ href: '/', label: 'Inicio', icon: 'home', mobilePlacement: 'bar' },
	{ href: '/movements', label: 'Movimientos', icon: 'movement', mobilePlacement: 'bar' },
	{ href: '/transfers', label: 'Transferencias', icon: 'transfer', mobilePlacement: 'bar' },
	{ href: '/reports', label: 'Reportes', icon: 'report', mobilePlacement: 'bar' },
	{ href: '/budgets', label: 'Presupuestos', icon: 'budget', mobilePlacement: 'more' },
	{ href: '/categories', label: 'Categorías', icon: 'category', mobilePlacement: 'more' },
	{
		href: '/payment-channels',
		label: 'Canales de pago',
		icon: 'payment-channel',
		mobilePlacement: 'more'
	},
	{ href: '/subscriptions', label: 'Suscripciones', icon: 'subscription', mobilePlacement: 'more' }
] as const satisfies readonly NavigationItem[];

export const mobileNavigationItems = navigationItems.filter(
	(item) => item.mobilePlacement === 'bar'
);

export const moreNavigationItems = navigationItems.filter(
	(item) => item.mobilePlacement === 'more'
);
