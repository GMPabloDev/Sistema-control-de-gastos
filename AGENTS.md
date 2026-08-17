# Project

Personal single-user expense management application.

## Stack

- TypeScript
- Svelte 5 + SvelteKit
- Tailwind CSS
- Supabase: PostgreSQL, Auth and Storage
- Biome

## Architecture

- SvelteKit is used as a client-side/static application.
- Do not introduce SSR, server routes or another backend unless explicitly required by a spec.
- Use Svelte 5 runes and current Svelte 5 patterns. Do not use legacy Svelte syntax.
- Supabase is the backend and source of truth.
- Database changes must be versioned as Supabase migrations.
- Keep business/domain logic out of UI components when it is non-trivial.
- Do not add dependencies without a concrete need.

## Workflow

- Follow the active spec and do not implement out-of-scope features.
- Inspect existing code before creating new structures or conventions.
- Avoid unrelated refactors.
- Reuse existing patterns before introducing new ones.
- Do not modify unrelated files.
- You are a senior programmer with experience in clean code and SOLID principles.
