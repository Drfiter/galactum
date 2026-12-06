# Informe del rework de UI/UX — Galactum v0.12

- **Rama:** `feat/ui-rework`, creada desde `main` (`d20e297`), que sirve de respaldo.
- **Sistema de diseño:** ver [UI_SISTEMA_DISENO.md](UI_SISTEMA_DISENO.md).

## 1. Auditoría (Etapa A)

- **Arquitectura.** Toda la interfaz se construye por código. No hay escenas `.tscn` de UI.
  - El kit central es `ui/ui.gd`: paleta, tema global, fuentes y constructores.
  - El HUD está en `ui/hud/hud.gd`.
  - Hay 24 ventanas que heredan de `ui/panels/window.gd` y se registran en `ui/game.gd` (`PANELS`).
  - El lienzo es de 1280×720 con `canvas_items` / `expand`, y la orientación es horizontal.
- **Problemas detectados (capturas "antes" de las 27 pantallas):**
  1. Todo usaba el mismo rectángulo oscuro con borde de 1 px: aspecto de panel web, sin jerarquía.
  2. La barra superior tenía 14 recursos con el mismo peso. Las monedas no se distinguían de los elementos.
  3. Los botones de acción, las pestañas activas y las fichas seleccionadas usaban el mismo relleno cian. En las fichas del Hangar el texto quedaba ilegible: blanco sobre cian.
  4. Las mejoras y compras usaban colores sin significado fijo (cian, verde o dorado según la ventana).
  5. Había textos de 11–12 px, ilegibles en teléfono.
  6. La cabecera de las ventanas era solo texto más una línea, sin identidad.
  7. Solo había animaciones al abrir ventanas y en los avisos, y no se podían reducir.
  8. **Fallo:** en inglés el árbol de investigación aparecía vacío. Las tecnologías traen la rama traducida y la lista de ramas no.
  9. El Menú se cortaba en pantallas de 900 px de alto.

## 2. Cambios implementados (Etapa C)

### Sistema visual centralizado
- **`ui/ui.gd`**
  - Tokens con significado fijo: cian interactivo, dorado para mejora o compra, verde positivo, rojo peligro, violeta premium.
  - Escala de espaciado y `MIN_FONT` de 13 px.
  - Chaflán de esquinas como firma visual (`StyleBoxFlat.corner_detail = 1`, sin texturas).
  - Variaciones nuevas del tema: `GameWindow`, `WindowHeader`, `CardViolet`, `HudCard`, `Dock`, `TabActive`, `NavButton`.
  - Estilos nuevos de botones: rellenos para la acción dominante, tonales para el resto, el contenido baja 2 px al pulsar.
  - Tooltip, TextEdit y selección con el estilo nuevo.
- **`ui/motion.gd`** (nuevo)
  - Funciones: `pop_in`, `fade_in`, `press`, `pulse`, `flash`, `stagger`, `bar_to`.
  - Usa tweens cortos sobre `scale` y `modulate`, que no mueven el layout ni bloquean toques.
  - Tiene la opción **Animaciones reducidas** (`user://settings.cfg`, `ui/reduce_motion`).
  - En modo sin pantalla (*headless*) queda inactivo.

### Pantallas
- **HUD** (`hud.gd`)
  - Retrato del Comandante en marco con chaflán.
  - Elementos en una tira ligera.
  - Monedas en cápsulas de color: créditos en dorado, Materia Oscura en violeta, energía en cian, plasma en rojo.
  - **Destello verde o rojo cuando un recurso sube o baja.**
  - Tarjetas de misión y flotas con estilo `HudCard`.
  - El botón Mapa/Nave es el control más visible.
  - La barra inferior es una sola placa (`Dock`) con botones sin caja.
  - Los accesos destacados llevan su color de significado.
  - El botón "¡Reclamar!" hace un pulso.
  - El pulso de la alerta de ataque queda estático si se reducen las animaciones.
- **Ventanas** (`window.gd`, `game.gd`)
  - Estilo `GameWindow` con banda de título, icono en placa y título en Orbitron.
  - Marcas de esquina dibujadas en `_draw()`, sin nodos extra.
  - Al abrir: oscurecido en fundido y ventana que crece desde 0.95.
- **Avisos** (`game.gd`): franja de color según el tipo de aviso y entrada animada.
- **Pestañas y selección** (14 paneles)
  - Las pestañas activas y las fichas seleccionadas usan `TabActive`: placa azul con base cian.
  - Ya no se confunden con el botón principal y el texto se lee.
- **Mejora de salas** (`room_panel.gd`)
  - Tarjeta dorada con placas "Nv actual → Nv siguiente".
  - Barra de nivel animada hasta el máximo.
  - Beneficios con el valor nuevo en verde.
  - Requisito faltante en rojo con icono, y aviso de recursos faltantes.
  - Botón **Mejorar** dorado.
- **Tienda** (`shop_panel.gd`)
  - Packs de Materia Oscura en tarjetas violetas; el pack único en dorado.
  - Cascos con etiqueta de categoría ("Casco · Cosmético").
  - Estado del casco: Equipada, En propiedad o Bloqueada.
  - Comparación con el casco actual: "Mismas estadísticas que tu casco actual".
  - Todas las compras usan botón dorado.
  - Las tarjetas entran escalonadas.
- **Recompensa** (`reward_popup.gd`): cada recompensa en su propia ficha (icono, cantidad y nombre), con entrada escalonada.
- **Combate** (`battle_panel.gd`)
  - Marcador en placa legible: atacante en cian, defensor en rojo.
  - Cartel de Victoria o Derrota con borde y brillo del color del resultado.
- **Investigación** (`research_panel.gd`)
  - Corregido el árbol vacío en inglés.
  - Colores de rama tomados de la paleta.
  - Botón Investigar en dorado.
- **Menú** (`settings_panel.gd`): tarjeta **Interfaz → Animaciones: Completas / Reducidas**, y columna con desplazamiento.
- **Traducciones:** 8 textos nuevos en `data/i18n_en.json` (`tools/check_i18n.py`: 0 sin traducir).

### Sin cambios (restricciones respetadas)
- No se tocaron reglas de combate, economía, protocolo cliente-servidor, servidor SSS, minería, exploración ni progresión.
- No se borraron escenas ni funcionalidades.
- Los cambios son de presentación. La única corrección de comportamiento es la búsqueda de ramas del árbol de investigación, que también es presentación.
- No se agregaron recursos externos: se reutilizan los SVG y las fuentes del proyecto (Exo 2 y Orbitron, SIL OFL).

## 3. Validación (Etapa D)

| Prueba | Resultado |
|---|---|
| `check_all` | 101 scripts, 0 con errores |
| `run_tests` | 24 OK |
| `feedback_checks` | **51 OK** (incluye 8 nuevas de `test_ui_system`) |
| `features_checks` | 214 OK |
| `server_smoke` | 0 fallos |
| Capturas `tests/shots_ui.tscn` | 27 pantallas a 1600×900, más un juego rápido a 2340×1080 (teléfono 19.5:9), 1024×768 (4:3) y 1280×720, sin errores de script |
| Capturas de combate `tests/shots_c.tscn` | Repetición de batalla con el marcador nuevo |

Las comprobaciones nuevas de `test_ui_system`:
- el tema tiene las variaciones del sistema;
- la barra inferior es un `Dock` con 8 botones;
- ningún texto queda bajo 13 px;
- las ventanas usan `GameWindow`;
- la opción de animaciones cambia, se guarda y se revierte;
- el árbol de investigación muestra tecnologías.

Para repetir las capturas:

```
GALACTUM_SHOTS_DIR=C:/ruta/ godot --path . --resolution 1600x900 res://tests/shots_ui.tscn
GALACTUM_SHOTS_SET=quick ...   # solo las pantallas principales
```

**Rendimiento:**
- No hay shaders ni desenfoques nuevos, ni texturas nuevas.
- No hay animaciones permanentes nuevas.
- Los estilos se comparten desde el tema.
- El destello de recursos solo se activa cuando un valor cambia.

## 4. Pendiente o propuesto (no implementado)

- **HUD de combate en tiempo real** (armas, habilidades, objetivos con vida y escudos): el combate de Galactum se resuelve en el servidor y se ve como informe o repetición, así que no hay armas ni habilidades activas que mostrar. Implementarlo requiere cambiar mecánicas, y está fuera del alcance de un rework visual.
- **Iconografía propia nueva:** se mantienen los SVG actuales del proyecto. Una familia de iconos unificada (trazo, grosor, esquina) sería el siguiente paso de arte.
- **Interior 3D de la nave** (`ship_deck_3d.gd` y la vista lateral): sus rótulos 3D conservan su estilo. No forman parte del sistema de Controles.
- **Portada** (`title.gd`): hereda el tema nuevo, pero no se rediseñó su composición.
