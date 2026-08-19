/// <reference types="@types/bun" />

import { createClient } from '@supabase/supabase-js';

// 1. Extraemos las variables asegurando que TypeScript entienda que son strings
const url = Bun.env.PUBLIC_SUPABASE_URL as string;
const serviceRoleKey = Bun.env.SUPABASE_SERVICE_ROLE_KEY as string;

// 2. Comprobación de seguridad (igual que tenías, pero ayuda a TS a saber que NO son undefined)
if (!url || !serviceRoleKey) {
	console.error(
		'❌ Faltan variables de entorno. Asegúrate de definir PUBLIC_SUPABASE_URL y SUPABASE_SERVICE_ROLE_KEY en el .env.'
	);
	process.exit(1);
}

// 3. Creamos el cliente de Supabase
const supabase = createClient(url, serviceRoleKey, { 
    auth: { persistSession: false } 
});

// 4. Envolvemos el código con await dentro de una función asíncrona principal (Main)
// Esto soluciona los problemas de "top-level await" en entornos TS estrictos
async function ejecutarLimpieza() {
    console.log('🧹 Conectando a Supabase para iniciar la limpieza...');

    // Usamos un casteo "as any" en el rpc si TS se queja de que la función no existe en los tipos automáticos de tu base de datos
    const { error } = await supabase.rpc('reset_app_data');

    if (error) {
        console.error(`❌ Error limpiando la base de datos: ${error.message}`);
        process.exit(1);
    }

    console.log('✅ Base de datos limpia con éxito.');
}

// Ejecutamos la función
ejecutarLimpieza();
