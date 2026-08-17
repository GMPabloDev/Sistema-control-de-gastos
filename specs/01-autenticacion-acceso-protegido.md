# SPEC 01 — Autenticación y acceso protegido

> **Status:** Implemented
> **Date:** 2026-08-16
> **Objective:** Permitir que el único usuario autorizado acceda mediante email y contraseña a las rutas privadas de la aplicación desde una sesión persistente de Supabase Auth.

## Scope

**In:**

- Inicio de sesión con email y contraseña mediante Supabase Auth.
- Creación manual del único usuario desde la administración de Supabase, sin registro público desde la aplicación ni desde la API pública de Auth.
- Restauración de la sesión persistida antes de decidir qué contenido mostrar.
- Protección en el cliente de todas las rutas de producto, comenzando por `/`, con redirección a `/login` cuando no exista una sesión válida.
- Retorno a la ruta interna solicitada después de iniciar sesión; si no existe un destino válido, retorno a `/`.
- Cierre de la sesión actual y redirección a `/login`.
- Estados visibles de inicialización, envío y error sin mostrar contenido privado durante la resolución de la sesión.
- Interfaz de acceso utilizable con teclado, ratón y controles táctiles tanto en escritorio como en pantallas móviles.

**Out of scope:**

- Registro de usuarios desde la aplicación.
- Recuperación o cambio de contraseña.
- Magic links, OAuth, autenticación telefónica, MFA y acceso anónimo.
- Roles, perfiles, organizaciones o autorización multiusuario.
- Tablas de dominio y sus políticas RLS; cada spec que introduzca datos deberá definir propiedad por usuario y RLS sobre sus propias tablas.
- Dashboard financiero, navegación definitiva y diseño visual completo de la aplicación autenticada.
- Instalación como PWA o empaquetado con Tauri.
- SSR, rutas de servidor o `@supabase/ssr`.

## Contracts and data

- Variables públicas requeridas: `PUBLIC_SUPABASE_URL` y `PUBLIC_SUPABASE_PUBLISHABLE_KEY`. Ninguna clave secreta o `service_role` puede llegar al cliente.
- `src/lib/supabase/client.ts` expondrá una única instancia del cliente de Supabase para navegador.
- `src/lib/auth/auth.svelte.ts` será la fuente reactiva compartida del estado de autenticación y expondrá, como mínimo, los estados `initializing`, `authenticated` y `unauthenticated`, el usuario actual y las operaciones de inicio y cierre de sesión.
- La sesión se obtendrá inicialmente con `supabase.auth.getSession()`, se mantendrá sincronizada con `supabase.auth.onAuthStateChange()` y se persistirá en el almacenamiento del navegador mediante el comportamiento de `supabase-js`.
- El acceso utilizará `supabase.auth.signInWithPassword({ email, password })`.
- El cierre utilizará `supabase.auth.signOut({ scope: 'local' })`; cerrar sesión en un dispositivo no cerrará las sesiones de otros dispositivos.
- `/login` será pública. `/` y las futuras rutas situadas dentro de `src/routes/(protected)/` requerirán una sesión autenticada.
- Una redirección desde `/login` solo aceptará rutas internas que comiencen por `/`; valores externos, malformados o que apunten de nuevo a `/login` se sustituirán por `/`.
- El formulario mostrará un mensaje genérico ante credenciales inválidas o fallos de acceso y no distinguirá si el email existe.
- Esta spec no crea tablas ni migraciones de base de datos.

## Implementation plan

1. Actualizar `supabase/config.toml` para deshabilitar el registro general y el registro por email, y aplicar la misma configuración de Auth al proyecto alojado; el usuario propietario se creará manualmente desde la administración de Supabase.
2. Crear `src/lib/supabase/client.ts` usando las variables públicas existentes y crear `src/lib/auth/auth.svelte.ts` para centralizar inicialización, cambios de sesión, acceso y cierre.
3. Crear `src/routes/+layout.ts` para declarar la aplicación como cliente sin SSR y actualizar `src/routes/+layout.svelte` para iniciar y liberar la suscripción global de autenticación.
4. Crear `src/routes/(protected)/+layout.svelte` como límite de acceso: mostrará el estado de inicialización, renderizará sus hijos solo con una sesión válida y redirigirá al acceso conservando el destino interno.
5. Trasladar la ruta raíz actual a `src/routes/(protected)/+page.svelte`, reemplazar el contenido inicial de SvelteKit por una vista autenticada mínima e incluir una acción visible para cerrar sesión, sin anticipar el dashboard.
6. Crear `src/routes/login/+page.svelte` con formulario de email y contraseña, redirección de usuarios ya autenticados, prevención de envíos duplicados y presentación accesible de errores.
7. Ajustar únicamente los estilos globales necesarios en `src/routes/layout.css` para que los estados y el formulario sean legibles, tengan foco visible y funcionen desde 320 px de ancho hasta escritorio.

## Acceptance criteria

- [ ] Un usuario creado manualmente en Supabase puede iniciar sesión con email y contraseña válidos y llega a `/` o al destino interno solicitado.
- [ ] Credenciales inválidas mantienen al usuario en `/login`, muestran un error genérico y permiten reintentar sin recargar la página.
- [ ] Durante la restauración inicial no se muestra contenido privado ni el formulario de acceso de manera transitoria antes de conocer la sesión.
- [ ] Acceder directamente a `/` sin sesión redirige a `/login`; después de autenticarse, el usuario vuelve al destino interno solicitado.
- [ ] Un destino externo, malformado o circular recibido por `/login` nunca provoca una redirección fuera de la aplicación y termina en `/`.
- [ ] Visitar `/login` con una sesión válida redirige a `/`.
- [ ] La sesión continúa activa después de recargar la página y de cerrar y volver a abrir el navegador o la PWA.
- [ ] Al cerrar sesión se elimina la sesión local, se muestra `/login` y ya no puede renderizarse una ruta protegida en ese dispositivo.
- [ ] El registro público está deshabilitado tanto en la configuración local como en el proyecto alojado, mientras que el usuario creado manualmente puede autenticarse. (MANUAL)
- [ ] El cliente utiliza exclusivamente la URL y la publishable key públicas; no existe una clave secreta o `service_role` en el bundle.
- [ ] El formulario puede completarse y enviarse solo con teclado, conserva foco visible, anuncia errores y sus controles son utilizables mediante interacción táctil.
- [ ] La vista de acceso y los estados de carga y error son utilizables sin desplazamiento horizontal a 320 px y en escritorio.
- [ ] La solución no introduce SSR, rutas de servidor, tablas, migraciones ni dependencias nuevas.
- [ ] `bun run check` y `bun run build` finalizan correctamente.

## Decisions

- Se usa email y contraseña porque no requiere proveedores externos ni convierte el correo en una dependencia para cada inicio de sesión.
- La cuenta se aprovisiona manualmente y el registro público se deshabilita porque la aplicación tiene un único usuario previsto.
- La sesión persiste hasta que el usuario cierre sesión para favorecer el uso frecuente desde navegador y una futura PWA.
- La recuperación de contraseña se pospone; cualquier incidencia inicial se gestionará desde Supabase.
- La protección de rutas del cliente evita mostrar la interfaz privada, pero la autorización real de los futuros datos se implementará con RLS en las specs que creen esas tablas.

## Risks

- Una sesión persistente seguirá disponible en un dispositivo perdido que permanezca desbloqueado. La primera mitigación es el bloqueo seguro del sistema operativo; la revocación remota o políticas adicionales de sesión requerirán otro alcance.
- La configuración alojada de Supabase puede divergir de `supabase/config.toml`. La implementación deberá comprobar manualmente que el registro remoto está deshabilitado antes de considerar cumplida la spec.
- Una guarda exclusivamente cliente no protege datos expuestos por la API. Ninguna tabla futura podrá exponerse sin RLS y políticas de propiedad verificadas.
