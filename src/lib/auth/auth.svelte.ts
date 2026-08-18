import type { Session, User } from '@supabase/supabase-js';
import { supabase } from '$lib/supabase/client';

type AuthStatus = 'initializing' | 'authenticated' | 'unauthenticated';

type AuthState = {
	status: AuthStatus;
	user: User | null;
};

let subscription: { unsubscribe: () => void } | null = null;
let initialized = false;
let state = $state<AuthState>({
	status: 'initializing',
	user: null
});

export const auth = {
	state,

	async initialize() {
		if (initialized) return;

		initialized = true;
		const { data } = await supabase.auth.getSession();
		this.updateState(data.session);

		const { data: authListener } = supabase.auth.onAuthStateChange((_event, session) => {
			this.updateState(session);
		});
		subscription = authListener.subscription;
	},

	async signIn(email: string, password: string) {
		const { error } = await supabase.auth.signInWithPassword({ email, password });
		return error ? 'No se pudo iniciar sesión. Verifica tus credenciales e inténtalo nuevamente.' : null;
	},

	async signOut() {
		const { error } = await supabase.auth.signOut({ scope: 'local' });
		return error ? 'No se pudo cerrar la sesión. Inténtalo nuevamente.' : null;
	},

	destroy() {
		subscription?.unsubscribe();
		subscription = null;
		initialized = false;
	},

	updateState(session: Session | null) {
		this.state.user = session?.user ?? null;
		this.state.status = session ? 'authenticated' : 'unauthenticated';
	}
};
