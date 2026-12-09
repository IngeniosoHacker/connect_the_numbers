# Notebook Games — guía rápida

(Antes «Líneas Numeradas». El idioma fuente del juego es **inglés**, con traducción al **español** hecha a mano).

## Abrir y reconstruir el juego
1. Abre **ConnectTheNumbers.rbxlx** con Roblox Studio (doble clic o File → Open).
2. **File → Game Settings → Security → "Enable Studio Access to API Services"** para que se guarden los datos (monedas, rachas, leaderboard).
3. Si cambias código en `src/` o textos, reconstruye el archivo desde la carpeta del proyecto:
   ```sh
   python3 localization/build.py                      # solo si cambiaste textos
   rojo build default.project.json -o ConnectTheNumbers.rbxlx
   ```
   Rojo y luau-lsp se instalan con **Rokit** (`rokit.toml` fija las versiones): `rokit install`.
   También puedes usar `rojo serve` + el plugin de Rojo para sincronizar con Studio en vivo.
4. Revisión de tipos (opcional): `rojo sourcemap default.project.json -o sourcemap.json` y
   `luau-lsp analyze --sourcemap=sourcemap.json --definitions=globalTypes.d.luau src`
   (las definiciones de Roblox se descargan de `https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau`).

El archivo antiguo `LineasNumeradas.rbxlx` ya no se actualiza.

## El parque y las zonas
Al darle a Play se genera un **mundo de papel** de ~300×300 studs, como si vivieras dentro de un cuaderno escolar (rama `paperworld`; el estilo plastilina está en `main`):
- **Suelo**: una hoja de cuaderno gigante con renglones azules, margen rojo, agujeros y espiral metálica en el borde. Debajo asoman el taco de hojas y la tapa de cartón.
- **Caminos**: reglas de madera con marcas y números hacia las zonas; cinta washi de rayas hacia la ruleta, el leaderboard y el estanque.
- **Plaza central**: un pósit gigante con la esquina doblada y un círculo hecho a compás con «You are here!» donde aparecen los jugadores. Detrás hay un cubilete con lápices y ceras.
- **Zonas**: una por **juego** (los clásicos del colegio cuando no hay maestro), en cartulinas del color de la zona, algo torcidas y con la esquina doblada. El arco de entrada de cada zona tiene postes hechos de manojos del material de ese juego: **rotuladores** (Conecta los números), **lapiceros** (Puntos y cajas) y **crayones** (Pintar cuadros), con una ficha de renglones clavada con chinchetas.
- **Navidad** (`Config.Christmas`): guirnaldas de lana roja colgadas entre lápices gigantes que cruzan los caminos, con **dibujos de papel coloreados con crayón** colgando (estrella, árbol, bastón, regalo, copo, muñeco de nieve, campana, calcetín, bola). Los pinos de origami llevan adornos y una estrella de papel, y hay **bastones de dulce** junto a algunos lápices (árboles-lápiz, vallas, guirnaldas y el cubilete de la plaza). `ENABLED = false` lo quita todo.
- **Paisaje**: montañas y pinos de origami (pirámides de papel con pliegues de dos tonos), lápices y ceras clavados en el suelo, arbustos de bolas de papel arrugado, flores de papel, pilas de libros, y grullas y aviones de papel (algunos volando). El estanque es un charco de acuarela con barquitos de papel.
- **Mobiliario**: farolas que son rotuladores fluorescentes con la punta encendida, bancos que son gomas de borrar, y vallas de lápices con una regla de travesaño.
- **Ruleta**: un molinillo de papel clavado en un lápiz. **Leaderboard**: una pizarra verde con marco de madera, tizas y patas de lápiz; el podio son pilas de libros.
- Textos del mapa con letra de rotulador (**Permanent Marker**) y a mano (**Patrick Hand**).
- Todo son Parts creadas con `src/server/Paper.lua`: colores (`Paper.COLORS`, `Paper.PAPERS`…) y piezas. `Paper.tri` construye cualquier triángulo con dos WedgeParts, la base de todos los pliegues de origami.

| Zona (juego) | Arco | Mesas (jugadores) | Color | Posición |
|---|---|---|---|---|
| **Connect the Numbers** | rotuladores | 2, 2, 4, 4 | naranja | norte |
| **Dots and Boxes** | lapiceros | 2, 2, 4, 4 | azul | oeste |
| **Paint the Squares** | crayones | 2, 2, 4, 4 | rosa | este |

En todas las zonas hay mesas **para 2** y **para 4 como máximo** (empiezan con 2; si llega alguien más antes de que acabe la cuenta atrás, entra).

Las mesas son material escolar: las de 2, una **tablilla con pinza** sobre patas de lápiz; las redondas, un **rollo de cinta washi** del color de la zona con tapa de cartón, sobre una barra de pegamento. Los asientos son **gomas de borrar** (el `Seat` real es invisible). Encima tienen, como detalle, **la hoja** de ese juego (puntos y una línea / rejilla de puntos con rayas / cuadros pintados) y, por asiento, **un rotulador, un lapicero o un crayón**.

### Puntos y cajas (`src/server/DotsGame.lua`, `Config.Dots`)
- El **primer jugador sentado elige el tamaño** del tablero en la pantalla de colores (`Config.Dots.SIZES`, de 3×3 a 7×7 cajas; por defecto `DEFAULT_SIZE = 5`). Se ve también en el cartel de la mesa (📐).
- Por turnos: **basta con tocar o hacer clic entre dos puntos** (en cualquier sitio cerca de esa raya, no hace falta arrastrar). Con ratón se ve la raya en tu color antes de hacer clic.
- Si cierras una caja (o dos), es tuya, se rellena con tu color y **la foto de tu avatar**, y **vuelves a tirar**. Al cerrarse todas, gana quien tenga más; empate = 🤝.
- Turno de `TURN_TIME` s; si se acaba, se traza una raya al azar por ti (para que nadie bloquee la mesa).

### Pintar cuadros (`src/server/PaintGame.lua`, `Config.Paint`)
- **Todos a la vez.** Cada jugador empieza con un bloque de 2×2 cerca de una esquina y solo puede pintar cuadros vacíos **pegados** a los suyos (sin diagonales). Mantén y arrastra: los cuadros se pintan en fila a un ritmo fijo igual para todos (`COOLDOWN`, `BURST`), así que arrastrar rápido no da ventaja.
- **Encerrar:** los cuadros vacíos forman huecos. Si los huecos que te quedan ya no tocan a ningún rival (te separan paredes de pintura y **los bordes de la hoja**), estás aislado. Si lo máximo que podrías llegar a pintar es menos que lo de algún rival, quedas **encerrado** y pierdes (tu pintura se queda como pared).
- Si nadie encierra a nadie, al llenarse la hoja o acabarse el tiempo (`TIME`) **gana quien haya pintado más**.
- Con textura de cera: sube `imagenes_ui/crayon_fill.png` y pega su ID en `Config.Images.CRAYON` (cada cuadro usa un trozo distinto, teñido del color del jugador). Sin ID, los cuadros son de color liso con un poco de variación.

La pantalla de juego es esa misma mesa **vista desde arriba**: el fondo es la hoja de cuaderno (renglones y margen) y el tablero es de cartón (redondo, o rectangular en duelos) con borde del color de la zona, la hoja en el centro y un rotulador por asiento del color que eligió cada jugador (gris si el asiento está vacío).

En la avenida norte están las plazas de la **ruleta diaria** (izquierda) y del **leaderboard + podio** (derecha), cada una con su arco.

### Cambiar el número de mesas o crear zonas
Todo está en `src/shared/Config.lua` → `Config.Table.ZONES`:
```lua
{ id = "dots", game = "dots", posts = "pens", tables = { 2, 2, 3, 4 }, color = Color3.fromRGB(80, 140, 255) },
```
- `game`: `"numbers"`, `"dots"` o `"paint"`. `posts`: postes del arco (`"markers"`, `"pens"`, `"crayons"`).
- `tables`: una entrada por mesa con sus jugadores (2 = mesa rectangular; 3 o más = redonda). El claro crece solo para que quepan. El mínimo para empezar es `MIN_PLAYERS = 2` en todas.
- `color`: color del arco, del borde de las mesas y de los letreros; la cartulina de la zona usa una versión más clara.
- Se admiten hasta 5 zonas (norte, oeste, este, suroeste, sureste). Si añades una zona nueva, añade su nombre `ZONE_<ID>` en `Strings.lua` y en `localization/es.lua`.
- Cuenta atrás: `COUNTDOWN` (con 2+ jugadores) y `FULL_COUNTDOWN` (cuando la mesa se llena).
- Monedas por ganar/perder y bonus: `Config.Coins` (ver «Monedas» más abajo).

## Números y niveles
- Hay **una pareja de cada número** (dos 1, dos 2, dos 3…) y se reparten **en orden de llegada**: el 1 al primero que se sentó, el 2 al segundo… y se repite. Los turnos siguen ese mismo orden.
- El **primer jugador sentado** elige el nivel en la pantalla de colores. Los demás lo ven, y aparece en el cartel de la mesa y arriba a la derecha durante la partida.

| Nivel | 2 jugadores | 3 jugadores | 4 jugadores | Duración aprox. |
|---|---|---|---|---|
| 😊 Normal | 10 (5 c/u) | 12 (4 c/u) | 12 (3 c/u) | ~1–2 min |
| 😠 Hard | 16 (8 c/u) | 15 (5 c/u) | 16 (4 c/u) | ~1,5–2,5 min |
| 😡 Difficult | 20 (10 c/u) | 18 (6 c/u) | 20 (5 c/u) | ~2–3,5 min |

Con 3 y 4 jugadores el total es múltiplo del número de jugadores: todos tienen las mismas parejas (si no, el que tiene una más necesita un turno más y sale perdiendo).

Cada turno une una pareja, así que la partida dura como mucho tantos turnos como parejas haya (con turnos reales de 5–10 s). Antes eran 3 por jugador: de 6 a 12 turnos. En los niveles altos los números son más pequeños y pueden estar más juntos, para que quepan en el mismo tablero.
Se ajusta en `Config.Levels` (`pairs` por número de jugadores, `dotRadius`, `minDotDistance`, `color`). Si añades un nivel, añade su texto `LEVEL_<ID>` en `Strings.lua` y en `es.lua`.

## Lupa para móvil
En pantallas táctiles el dedo tapa la línea. Mientras dibujas aparece una **lupa redonda encima del dedo** con esa zona del tablero ampliada ×2,5 y un punto donde está el dedo (si no cabe arriba, sale al lado). Ajustes en `Config.Zoom` (`FACTOR`, `SIZE`, `OFFSET`). Para verla en PC pon `MOUSE = true`, o prueba en Studio con el **Device Emulator** (Test → Device) eligiendo un móvil.

## Tienda y temas
La tienda tiene tres secciones (más Pincel y VIP en la tienda del lobby):
- **Colores**: colores lisos, se desbloquean con monedas.
- **Efectos**: diseños de la línea. Los ⭐ **premium** se compran con **Robux** y llevan marco dorado: por ahora los degradados y la serpiente. El resto se compra con monedas.
- **Números**: formas y rellenos de los números, con monedas.

**Temas**: una forma y un efecto que combinan, pero se compran por separado ("Goes with: …"). Así el jugador ahorra monedas y vuelve a jugar para completar su tema favorito. El primero es el **tema serpiente**: efecto Serpiente (premium) + números Manzana 🍎 (350 monedas). Para crear otro tema:
1. Añade la forma en `Catalog.SHAPES` con `matchEffect = "<efecto>"`.
2. Añade el efecto en `Catalog.EFFECTS` con `match = "<forma>"` (y `robux` + `productId` si es premium).
3. Añade sus nombres `ITEM_SHAPE_<ID>` / `ITEM_EFFECT_<ID>` en `Strings.lua` y `es.lua`.

En la mesa, la pantalla de elegir color tiene una casilla **➕** y un botón **🎨 More options** que abren la tienda en esas tres secciones. En Colores, el botón dice **Use** (elige ese color en la mesa) o **Taken** si lo tiene otro jugador.

La manzana se dibuja con tallo y hoja mientras no tenga imagen. Para usar la silueta, sube `imagenes_formas/apple.png` y pega su ID en `image`.

## Monedas 🪙 (antes gemas)
Se guardan en el mismo campo del DataStore que las gemas, así que nadie pierde lo que tenía. Ajustes en `Config.Coins`.
- **Ganar**: 40 / 60 / 85 según el nivel (Normal / Hard / Difficult), ×1,4 con 3 jugadores y ×1,75 con 4.
- **Perder**: 8 + 1 por cada pareja que uniste (premio de consolación).
- **Bonus al unir una pareja** (se cobran al momento):
  - ⚡ **Rápida**: la uniste en 6 s o menos desde que empezó tu turno → +2.
  - Dificultad del camino (`server/Difficulty.lua`): 🧩 Tricky +3 · 🧠 Hard path +6 · 🔥 Epic path +10.
  - Al que la une le salta una **tarjeta de bonus** (más grande y vistosa cuanto más difícil; la 🔥 tiembla y suelta chispas) y las monedas salen del final de la línea y **vuelan hasta el contador 🪙** del panel izquierdo, que va sumando al llegar cada una (`client/BonusFx.lua`). Los demás jugadores ven el aviso normal abajo.

**Cómo se mide la dificultad**: con el tablero tal como estaba *antes* de unir la pareja, la búsqueda A* (`server/AutoPath.lua`; usa un montículo que mantiene los caminos candidatos ordenados por coste) calcula el camino libre más corto.
- **Desvío** = ese camino ÷ la línea recta (≥1,35 → 1, ≥1,9 → 2, ≥2,7 → 3).
- **Estrechez**: se repite con un pincel 2× y 3,5× más gordo; si ya no cabe, pasaste por un hueco estrecho.
- Nivel = el mayor de los dos, +1 si hay las dos cosas, máximo 3. Si ni la búsqueda encuentra camino y tú lo uniste, es épica.
Como se mide el tablero y no tu trazo, hacer garabatos largos no da bonus.

Ritmo estimado: ~18–20 monedas/min jugando 2 contra 2, parecido a lo que daban las gemas, así que los precios de la tienda siguen valiendo lo mismo.

## Música
- `Config.Music.LOBBY`: música ambiental en el parque y en la mesa antes de empezar.
- `Config.Music.GAME`: música tensa mientras se juega (turnos y revivir). Vuelve la del lobby en los resultados.
- Pega los IDs así: `"rbxassetid://123456789"`. Si un ID está vacío, esa música no suena. Volumen y fundido: `VOLUME` y `FADE`.

**Cómo importar tu música:** Creator Hub → Creations → Development Items → Audio → *Import*, o en Studio desde el Asset Manager (Bulk Import). Requisitos de Roblox:
- Formato **.ogg** o **.mp3** (recomendado; también acepta .wav y .flac).
- Menos de **7 minutos** y menos de **20 MB**.
- Frecuencia de muestreo de **48 kHz o menos**; mono o estéreo.
- Límite de importación: 100 audios cada 30 días (2000 si tu cuenta está verificada con ID).
- Debes tener los derechos de la música.

Exporta los bucles con el final unido al principio (sin silencio) para que el `Looped` no se note.

### Usar tu propio mapa
Si en Workspace ya existe una carpeta **`Lobby`**, no se genera el parque: se usa lo que haya. Las mesas se buscan por nombre `<zona>_<n>` (`numbers_1`, `dots_2`, `paint_3`…) y deben contener asientos `Seat`; las que falten se crean en su sitio. La ruleta se busca como pieza `Ruleta`.

## Textos e idiomas
- **`src/shared/Strings.lua`** — todos los textos en inglés, con clave: `TURN_OF = "{name}'s turn"`.
- **`localization/es.lua`** — la traducción al español con las mismas claves: `TURN_OF = "Turno de {name}"`.
- **`localization/build.py`** — genera `localization/GameStrings.csv`; Rojo lo convierte en la LocalizationTable `LocalizationService.GameStrings` (columnas `en` y `es`).
- El cliente traduce con `Loc.T(clave, params)` (`src/client/Loc.lua`), que usa el Translator del jugador y, si algo falla, el inglés de `Strings.lua`.
- El servidor **nunca envía frases**: manda la clave y los parámetros, p. ej. `Net.send(p, "toast", "PLAYER_DIED", { name = ..., reason = "HIT_LINE" })`. El parámetro `reason` es un código que se traduce con `REASON_<código>`, y un parámetro `{ key = "CLAVE" }` se traduce antes de insertarse (nombres de objetos o de zonas).
- Los carteles del mapa (zonas, mesas, ruleta, leaderboard) usan el texto inglés fijo de `Strings` sin nombres ni números, así la traducción automática de Roblox los encuentra en la tabla. Los números y nombres van en etiquetas con `AutoLocalize = false`.
- Los textos de la interfaz del cliente también tienen `AutoLocalize = false`, porque ya se traducen con `Loc.T`.

### Añadir o cambiar un texto
1. Añade la clave en `src/shared/Strings.lua` (una por línea: `CLAVE = "texto",`).
2. Añade la misma clave en `localization/es.lua`, con los mismos `{parámetros}`.
3. Ejecuta `python3 localization/build.py`. Si falta una traducción o no coinciden los parámetros, el script te lo dice.
4. Úsala: en el cliente `L("CLAVE", { n = 3 })`; desde el servidor `Net.send(player, "toast", "CLAVE", { n = 3 })`.
5. Reconstruye con `rojo build`.

Para un objeto nuevo del catálogo, la clave es `ITEM_<CATEGORÍA>_<ID>` (p. ej. `ITEM_COLOR_AZUL`). Para un premio de la ruleta, pon la clave en su `label` (`{n}` = `amount`).

### Activar la traducción en Roblox (Creator Dashboard)
Creator Dashboard → tu experiencia → **Audience → Localization**:
1. **Source language: English**.
2. **Add languages**: Spanish y los que quieras.
3. Activa **"Capture text from experience UI while users play"** (registra los carteles del mapa).
4. Activa **"Use Translated Content"**.
5. En cada idioma, activa la **traducción automática** (Automatic translation). El español ya viene traducido a mano en `GameStrings`; los demás idiomas los rellena Roblox.
6. Para que la traducción automática cubra también los textos por clave (toasts, menús…), sube `localization/GameStrings.csv` a la tabla en la nube. En Studio: **Localization Tools → Cloud Localization Table → Upload CSV**.
7. Traduce el **nombre** ("Connect the Numbers" → p. ej. "Conecta los números") y la **descripción** del juego en cada idioma (Localization → idioma → Experience information).

## Probar en Studio
- **Cada zona:** pestaña **Test → Clients and Servers**, elige **2**, **3** o **4** jugadores → **Start**. En cada ventana de cliente camina desde la plaza hasta la zona y siéntate:
  - **Connect the Numbers** (norte), **Dots and Boxes** (oeste) y **Paint the Squares** (este): cada zona tiene mesas de 2, 2, 4 y 4. Con 2 jugadores en una mesa de 2 se llena y empieza en 3 s; en una de 4 empieza en 12 s (3 s si se llena).
  - Comprueba que el cartel de la mesa muestra `👥 n/capacidad` y cambia entre "Sit down to play", "Starting soon!" y "Game in progress".
- **Ver el juego en español:** en Studio, **Test → Player emulator** (o *Localization Tools → Test Language*) → idioma **Spanish (es-es)** y dale a Play. La interfaz, los avisos y los carteles deben salir en español. Con el idioma en inglés sale el texto original.

## Antes de publicar (Creator Dashboard → tu experiencia → Monetization)
1. **Developer Products** — crea uno por cada precio y pega su ID en `Config`:
   - Pincel (rotuladores): 8 px y 6 px (`Config.Brush.PRODUCTS`). El de 10 px se compra con monedas.
   - Revivir: 1.ª, 2.ª, 3.ª y 4.ª compra de la partida (`Config.Revive.PRODUCTS`)
2. **Game Pass VIP** — créalo y pega su ID en `Config.VIP.GAMEPASS_ID`.
   - **Objetos premium del catálogo** (Developer Products, uno por objeto): pega el ID en su `productId` de `Catalog.lua`. Precios recomendados: degradados (atardecer, océano, caramelo) 49 R$ cada uno, serpiente 99 R$. Se compran una vez y quedan para siempre (se guardan en `owned`, como los de monedas).
3. **Imágenes de formas** — sube las PNG de `imagenes_formas/` (Creator Hub → Development Items → Decals/Images) y pega cada ID en `Catalog.SHAPES` (`image = "rbxassetid://..."`). Sin imagen, la forma se ve como círculo.
   - **Monedas, Robux y crayón** — `imagenes_ui/coin.png`, `robux.png` y `crayon_fill.png` → `Config.Images` (`COIN`, `ROBUX`, `CRAYON`). Con ID, el emoji 🪙 y el texto «⭐ R$» se cambian por el icono en contadores y botones de precio; sin ID se queda el texto.
   - **Adornos navideños** — las PNG de `imagenes_navidad/` → `Config.Christmas.ORNAMENTS` (`image`). Sin ID, la tarjeta de papel muestra un emoji. Los dibujos se generan con `python3 herramientas/dibujos_crayon.py <carpeta>` (necesita Pillow y NumPy).
4. **Sonidos de memes** — búscalos en el Creator Store (Toolbox → Audio), copia sus IDs y ponlos en `Config.Sounds` (`CONNECT`, `DEATH`, `WIN`, `SPIN`, `BONUS`, `COIN`). Usa solo audios que Roblox permita usar en tu experiencia.
5. Nombres de los productos en el Dashboard: ponlos en inglés y tradúcelos en Localization.

Mientras un ID valga `0`, en Studio la compra se **simula gratis** para que puedas probarlo todo.

## Reglas implementadas
- Te sientas en una mesa de la zona que quieras (2, 3 o 4 jugadores) → eliges color (los ocupados salen tachados) y el primero elige el nivel → con 2+ jugadores empieza la cuenta atrás (3 s si la mesa se llena).
- Por turnos, en orden de llegada, unes una de tus parejas. Mueres si tocas cualquier línea (también la tuya), otro número o el borde.
- Al morir: ventana de 10 s para **revivir** ("Don't lose your N win streak!" si tienes racha). El **primer revivir de cada partida es gratis** (`Config.Revive.FREE_PER_MATCH`); los siguientes cuestan Robux con precio escalonado, o un "Revivir" ganado en la ruleta. Al revivir se borra la línea del choque y repites el turno.
- Botón **🚪 Salir** arriba a la izquierda en la pantalla de la mesa. En plena partida pide un segundo toque, porque salir cuenta como quedar eliminado. El servidor te levanta del asiento y te aparta un paso para que no te vuelvas a sentar sin querer.
- A veces una pareja no se puede unir (no queda camino libre). Es parte del juego; por eso **no hay auto-línea**: sería vender algo que no siempre puede funcionar.
- Gana quien une todas sus parejas o el último vivo. Monedas: el ganador cobra según nivel y rivales, los demás un premio pequeño, y hay bonus por conexiones rápidas o difíciles.
- **Rotuladores (grosor de línea)**: 12 → 10 → 8 → 6 px. Más fino = pasa por huecos más pequeños (afecta a las colisiones de verdad). En la partida hay una **bandeja de rotuladores** a la derecha, un rotulador por grosor dibujado con su grosor real:
  - resaltado (✓) = el que usas; color normal = desbloqueado (tócalo para cambiar, también fuera de tu turno, pero no a mitad de una línea); gris con 🔒 y precio = bloqueado.
  - **10 px**: se desbloquea en la partida al unir la mitad de tus parejas, o para siempre por 300 monedas (dos toques para confirmar).
  - **8 y 6 px**: para siempre con Robux (99 y 199 R$). Al comprarlo se elige solo.
  - Ajustes: `Config.Brush` (`COINS`, `PRODUCTS`, `MATCH_UNLOCK_TIER`). Comprar un grosor desbloquea también los anteriores.
- **VIP** (299 R$ recomendado): pincel de 10 px, colores exclusivos.
- **Ruleta** cada 24 h con premios de Robux (revivir, pincel, monedas).
- **Leaderboard** de victorias y top 3 bailando en el podio.

## Precios recomendados (análisis económico)
| Producto | Precio |
|---|---|
| Rotulador 10 px | 300 monedas |
| Rotulador 8 / 6 px | 99 / 199 R$ |
| Revivir (1.ª→4.ª en la partida) | 15 → 29 → 49 → 99 R$ |
| VIP (Game Pass) | 299 R$ |

- El juego lee el precio real de cada producto desde Roblox, así que puedes activar **Managed Pricing / Price Optimization** y **Regional Pricing** sin tocar el código.
- Pon **Game Settings → Avatar → R15** (solo R15): es requisito para cobrar la tasa DevEx mejorada de EE. UU. 18+ en las compras que califiquen.
