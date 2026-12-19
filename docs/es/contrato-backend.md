# Contrato del backend (Supabase)

> Documento para **Izan** (dueño del backend) y **Valera** (dueño del cliente).
> Define qué tablas existen, qué puede hacer el cliente y qué devuelve cada función.
> Es una **propuesta**: lo revisamos juntos, y cuando los dos digamos "ok",
> el cliente se programa contra esto. Si algo cambia, se cambia primero aquí.
>
> Las reglas de juego (puntos, monedas, precios) están en `docs/04-pravila-igry.md`
> (en ruso). Lo esencial está resumido abajo en la sección 2.

---

## 0. Principios (no negociables, vienen del subject)

1. **Contraseñas hasheadas** → las gestiona Supabase Auth (bcrypt). Nunca guardamos ni vemos contraseñas.
2. **Sin SQL injection** → el cliente nunca construye SQL con strings. Solo llama a la API
   de tablas o a funciones RPC con parámetros. Dentro de las funciones, nada de `EXECUTE` con
   texto concatenado.
3. **Sin credenciales en el repo** → URL y `anon key` en `env.json` (en `.gitignore`).
   La `service_role key` **jamás** sale de tu máquina (ni en el cliente, ni en git, ni en Discord).
4. **El cliente no toca la economía directamente** → monedas, puntuación, vidas e inventario
   solo cambian a través de funciones `SECURITY DEFINER`. El cliente **no** tiene permiso de
   `INSERT/UPDATE/DELETE` en ninguna tabla.

Por qué el punto 4: la `anon key` está dentro del APK; cualquiera la extrae en un minuto.
Si RLS deja hacer `update profiles set coins = 999999 where id = auth.uid()`, el juego está roto.
Es exactamente lo que un evaluador puede preguntar.

---

## 1. Configuración del proyecto

- [ ] Proyecto en Supabase (región EU).
- [ ] **Authentication → Email → desactivar "Confirm email".** Si no, los 20 usuarios de
      seed con emails falsos no pueden entrar y el registro en la defensa depende del correo.
- [ ] Longitud mínima de contraseña en Auth = 8 (el cliente valida el resto de reglas).
- [ ] Todo el SQL en el repo como migraciones: `supabase/migrations/NNNN_descripcion.sql`
      (con Supabase CLI: `supabase migration new ...`). Nada de cambios "a mano" en el
      dashboard que no estén en una migración — si no, el proyecto no se puede recrear.

---

## 2. Reglas de negocio (resumen)

- Solo **las victorias** se guardan. Una derrota no cambia nada en la BD.
- `best(usuario, nivel)` = la mejor puntuación de todas las victorias en ese nivel.
- `total_score(usuario) = Σ best(usuario, nivel)` sobre los niveles completados.
  **Invariante** — conviene tener un test que lo compruebe.
- Monedas: se suman en **cada** victoria, también al repetir un nivel.
- `next_stage = (máximo nivel completado) + 1`, tope 10. Solo se puede enviar resultado
  de un nivel `≤ next_stage`.
- `max_lives`: empieza en 3, máximo 6. `life_plus` suma 1, precio `1500 × (max_lives − 2)`.
- Skins: 2 de pala y 2 de bola como mínimo. Un skin se compra una sola vez.

Ejemplo (repetir nivel 3): best(3) = 2000, total = 9300, coins = 2940.
Victoria con 2500 puntos y 410 monedas →
best(3) = 2500, total = 9300 − 2000 + 2500 = **9800**, coins = **3350**.

---

## 3. Esquema

```text
profiles
  id              uuid  PK, references auth.users(id) on delete cascade
  username        text  not null, check (username ~ '^[A-Za-z0-9]{3,10}$')
  coins           int   not null default 0, check (coins >= 0)
  max_lives       int   not null default 3, check (max_lives between 3 and 6)
  total_score     int   not null default 0, check (total_score >= 0)
  equipped_paddle text  null, references items(id)
  equipped_ball   text  null, references items(id)
  created_at      timestamptz not null default now()
  -- índice único: lower(username)   ← "Valera" y "valera" son el mismo usuario

stages
  id          int  PK            (1..10)
  name        text not null
  max_score   int  not null      ← suma de puntos de todos los ladrillos
  max_coins   int  not null      ← suma de monedas de todos los ladrillos
  -- se genera con un script a partir de assets/stages/*.json, NO a mano

stage_progress
  user_id      uuid references profiles(id) on delete cascade
  stage_id     int  references stages(id)
  best_score   int  not null check (best_score >= 0)
  completed_at timestamptz not null default now()
  PK (user_id, stage_id)

items
  id          text PK            ('life_plus', 'paddle_wood', 'paddle_neon', 'ball_fire', 'ball_pixel')
  kind        text not null check (kind in ('life_plus','paddle_skin','ball_skin'))
  name        text not null
  description text not null
  base_price  int  not null check (base_price > 0)

inventory
  user_id      uuid references profiles(id) on delete cascade
  item_id      text references items(id)
  purchased_at timestamptz not null default now()
  PK (user_id, item_id)
  -- life_plus NUNCA entra aquí: solo sube max_lives

stage_attempts                    ← idempotencia (ver submit_stage_result)
  attempt_id   uuid PK
  user_id      uuid references profiles(id) on delete cascade
  stage_id     int
  submitted_at timestamptz not null default now()
```

**Ojo: el email NO va en `profiles`.** Ya está en `auth.users`. Si lo duplicamos en una tabla
que el leaderboard puede leer, filtramos emails de todos los jugadores.

### Creación del perfil

Trigger `on auth.users insert` → función `handle_new_user()` (`SECURITY DEFINER`) que crea
la fila en `profiles` con `username = new.raw_user_meta_data->>'username'`.
Si el username es inválido o está ocupado, el trigger falla y el registro entero se cancela
(así no quedan usuarios sin perfil).

Problema: en ese caso Supabase devuelve un error genérico ("Database error saving new user"),
y el cliente no puede distinguir "username ocupado" de otro fallo. Por eso existe
`is_username_available` (sección 5), que el cliente llama **antes** del `signUp`.
El trigger sigue siendo la última barrera (por si dos personas registran el mismo nombre a la vez).

---

## 4. RLS (Row Level Security)

Activado en **todas** las tablas.

| Tabla | SELECT | INSERT / UPDATE / DELETE |
|---|---|---|
| `profiles` | solo la propia fila (`id = auth.uid()`) | ❌ nadie desde el cliente |
| `stage_progress` | solo las propias | ❌ |
| `inventory` | solo las propias | ❌ |
| `items` | todos los autenticados | ❌ |
| `stages` | todos los autenticados | ❌ |
| `stage_attempts` | ❌ | ❌ |

El leaderboard necesita ver usernames de otros → se hace con una función (`get_leaderboard`),
**no** abriendo `profiles` a todo el mundo.

Recordatorio técnico: las funciones `SECURITY DEFINER` se ejecutan con permisos del dueño y
**ignoran RLS**. Por eso dentro de cada una:
- siempre usar `auth.uid()`, nunca un `user_id` que venga del cliente;
- `set search_path = public` (o vacío y nombres cualificados) para evitar ataques de search_path;
- `revoke execute ... from public` y `grant execute ... to authenticated` (o `anon` solo donde se indica).

---

## 5. Funciones (API para el cliente)

Formato de error: `raise exception '<codigo>' using errcode = 'P0001';`
El cliente lee el mensaje y lo traduce. Códigos válidos (no inventar otros sin avisar):

```
invalid_input  username_taken  not_enough_coins  already_owned
not_owned      item_not_found  max_lives_reached stage_locked
```

### 5.1 `is_username_available(p_username text) → boolean`
- Rol: `anon` y `authenticated`.
- `true` si el formato es válido **y** no existe `lower(username) = lower(p_username)`.

### 5.2 Login por username **o** email (R-AUTH-8)

Supabase Auth solo hace login por email. Hay que traducir username → email **en el servidor**.

**Opción A (recomendada): Edge Function `login`.**
- `POST { "identifier": "...", "password": "..." }`
- Si `identifier` contiene `@` → es email. Si no → buscar el email en `auth.users`
  unido a `profiles` por `lower(username)` (con la service role, **dentro** de la función).
- Llama a `signInWithPassword` y devuelve `{ access_token, refresh_token }`.
- Si algo falla (usuario no existe o contraseña mala) → **el mismo** error `invalid_credentials`.
  Nunca decir "ese usuario no existe": eso permite averiguar qué usernames existen.
- El cliente hace `supabase.auth.setSession(refresh_token)`.

**Opción B (más simple, con un defecto): RPC `email_for_login(p_identifier text) → text`**, rol `anon`.
- Funciona, pero **devuelve el email de cualquier usuario a quien sepa su username**.
  Es una fuga de datos personales. Si elegimos B, hay que poder explicarlo en la defensa.

### 5.3 `get_me() → json`
```json
{ "id": "uuid", "username": "valera", "email": "v@x.com",
  "coins": 2940, "max_lives": 4, "total_score": 9300,
  "equipped_paddle": "paddle_wood", "equipped_ball": null,
  "next_stage": 5 }
```
`email` sale de `auth.users` (solo el propio). `next_stage` se calcula, no se guarda.

### 5.4 `get_completed_stages() → json`
```json
[ { "stage_id": 1, "name": "Primer ladrillo", "best_score": 800 }, ... ]
```
Ordenado por `stage_id`.

### 5.5 `submit_stage_result(p_attempt_id uuid, p_stage_id int, p_score int, p_coins int) → json`
El cliente **solo la llama al ganar**. En **una transacción**:
1. Si `p_attempt_id` ya existe en `stage_attempts` → devolver el estado actual con
   `coins_added = 0` (reintento por red caída; no dar monedas dos veces).
2. `p_stage_id` debe existir y ser `≤ next_stage`, si no → `stage_locked`.
3. `0 ≤ p_score ≤ stages.max_score` y `0 ≤ p_coins ≤ stages.max_coins`, si no → `invalid_input`.
4. Upsert en `stage_progress` con `best_score = greatest(anterior, p_score)`.
5. `total_score += max(0, p_score − anterior)` (o recalcular la suma, más lento pero a prueba de bugs).
6. `coins += p_coins`.
7. Insertar `p_attempt_id` en `stage_attempts`.

Devuelve:
```json
{ "previous_best": 2000, "new_score": 2500, "saved_best": 2500,
  "coins_added": 410, "total_score": 9800, "coins": 3350, "next_stage": 5 }
```
`previous_best` es `null` si es la primera victoria en ese nivel.
Es justo lo que pide la pantalla de IV.5 ("Last / New / Saved score / Coins added").

### 5.6 `get_shop() → json`
Items que el usuario **puede** comprar, con el precio efectivo:
- skins no comprados;
- `life_plus` solo si `max_lives < 6`, con `price = base_price × (max_lives − 2)`.
```json
[ { "id": "life_plus", "kind": "life_plus", "name": "Life+", "description": "...", "price": 3000 }, ... ]
```

### 5.7 `buy_item(p_item_id text) → json`
Una transacción, con `select ... for update` sobre la fila de `profiles` (evita doble compra con
dos toques rápidos):
- item no existe → `item_not_found`; skin ya comprado → `already_owned`;
  `life_plus` con `max_lives = 6` → `max_lives_reached`; monedas insuficientes → `not_enough_coins`.
- Skin → insertar en `inventory`. `life_plus` → `max_lives += 1`.
- Restar monedas.

Devuelve `{ "coins": 1940, "max_lives": 5 }`.

### 5.8 `get_inventory() → json`
```json
[ { "id": "paddle_wood", "kind": "paddle_skin", "name": "...", "description": "...", "equipped": true }, ... ]
```
Sin `life_plus`.

### 5.9 `equip_item(p_kind text, p_item_id text) → void`
- `p_kind` ∈ `paddle_skin`, `ball_skin`. `p_item_id = null` → quitar el skin.
- Si `p_item_id` no está en el inventario del usuario o no es de ese `kind` → `not_owned`.

### 5.10 `get_leaderboard() → json`
```json
{ "top": [ { "rank": 1, "username": "toto", "total_score": 50765 }, ... (máx. 10) ],
  "me":  { "rank": 14, "username": "valera", "total_score": 9300 } }
```
- Ranking con `rank() over (order by total_score desc)`: empatados comparten puesto (1, 2, 2, 4).
  Dentro del mismo puesto, ordenar por `username` para que la lista sea estable.
- Solo devuelve `username`, `total_score`, `rank`. **Nada** de email, id ni monedas de otros.

### 5.11 `reset_progress() → void`
Borra `stage_progress` e `inventory` del usuario; `coins = 0`, `total_score = 0`,
`max_lives = 3`, skins a `null`. La cuenta sigue existiendo.

### 5.12 `change_username(p_username text) → void`
Mismas reglas que el registro → `invalid_input` / `username_taken`.

### 5.13 Cambiar contraseña / borrar cuenta
- Cambiar contraseña: el cliente primero **verifica la contraseña actual** (login de nuevo),
  luego `supabase.auth.updateUser(password: nueva)`. No hace falta SQL.
- Borrar cuenta: el cliente verifica la contraseña, luego llama a `delete_my_account()`
  (`SECURITY DEFINER`, `delete from auth.users where id = auth.uid()`). El `on delete cascade`
  borra todo lo demás. Comprobar que **de verdad** se borran las filas de todas las tablas.

---

## 6. Seed: 20 usuarios (R-GEN-8)

- Script en `scripts/seed/` (Python o Node, como prefieras) que usa la **service role key**
  desde una variable de entorno local (`SUPABASE_SERVICE_ROLE_KEY`), nunca escrita en el código.
- Crea usuarios con la Admin API (`createUser` con `email_confirm: true`) y luego rellena
  `stage_progress`, `coins`, `inventory`, `max_lives` con SQL.
- **Las contraseñas de los usuarios de seed tampoco van al repo** (son credenciales).
  Opción: el script lee `SEED_PASSWORD` del entorno, o genera las contraseñas y las escribe en
  `scripts/seed/users.local.json` (en `.gitignore`). En la defensa enseñamos ese fichero.
- Variedad: ~3 usuarios sin progreso, varios a medias, ~3 con los 10 niveles,
  alguno con skins equipados, alguno con `max_lives` 5–6, y empates en el leaderboard
  (para enseñar cómo se resuelven).
- El script debe ser **re-ejecutable**: borrar los usuarios de seed y crearlos de nuevo.

---

## 7. Que el proyecto no se duerma

El plan gratuito pausa proyectos con poca actividad en 7 días.
- GitHub Action con `cron` diario que llama a una RPC barata (`is_username_available('ping')`).
  La URL y la `anon key` van en **GitHub Secrets**, no en el workflow.
- El día antes de la defensa: abrir el dashboard y comprobar que el proyecto está activo.

---

## 8. Checklist de seguridad antes de cada merge a `main`

- [ ] RLS activado en todas las tablas (`select relname, relrowsecurity from pg_class ...`).
- [ ] Con la `anon key` + sesión de usuario A: `update profiles set coins = 999999` → **falla**.
- [ ] Usuario A no puede leer `stage_progress` ni `inventory` de B.
- [ ] Ninguna función `SECURITY DEFINER` recibe `user_id` como parámetro.
- [ ] Todas tienen `set search_path`.
- [ ] `get_leaderboard` no devuelve emails.
- [ ] `gitleaks detect` → 0 resultados.

---

## 9. Reparto y orden

| Paso | Qué | Para cuándo |
|---|---|---|
| 1 | Proyecto + `profiles` + trigger + `is_username_available` + login (5.2) | spike, antes del 31/12 |
| 2 | `stages`, `stage_progress`, `get_me`, `submit_stage_result`, `get_leaderboard` | M1, antes del 18/01 |
| 3 | `stage_attempts` + validación de máximos (script que genera `stages` desde JSON) | M2, antes del 08/02 |
| 4 | Tienda, inventario, settings (5.6–5.13) | M3, antes del 01/03 |
| 5 | Seed de 20 usuarios + tests de RLS + keep-alive | M4, antes del 15/03 |

Cada paso como PR con las migraciones; Valera lo revisa y tú revisas el cliente que lo usa.
La idea es que en la defensa **los dos** podamos explicar todo esto.
