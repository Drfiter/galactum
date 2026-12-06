# Galactum — Sistema de diseño de la interfaz

Este documento describe la identidad visual de Galactum. Esa identidad está implementada en `ui/ui.gd` (tokens y tema) y en `ui/motion.gd` (animaciones).
Cualquier pantalla nueva debe construirse con estas piezas. No se deben agregar colores ni StyleBox sueltos en cada panel.

## 1. Dirección

- **Para usarlo**, sigue la lógica de los juegos de estrategia móviles (Clash of Clans, Lords Mobile, Rise of Kingdoms):
  - recursos siempre visibles arriba;
  - navegación fija abajo;
  - accesos destacados a un lado;
  - un único botón dominante por ventana;
  - precios y requisitos junto al botón que los gasta.
- **Para la identidad**, usa la estética de una consola de puente de mando:
  - superficies azul espacial;
  - esquinas cortadas en diagonal (chaflanes);
  - una línea de acento luminosa por panel, no en todos los bordes;
  - tipografía técnica (Orbitron) solo en títulos.
  - Toma como referencia la sobriedad de EVE Online y Destiny 2, sin copiar sus recursos.
- **Regla de oro:** debe verse bien sin animaciones. El movimiento solo confirma o dirige la atención.

## 2. Paleta (con significado fijo)

| Token | Color | Uso único |
|---|---|---|
| `BG` | `#060b14` | Fondo, barras del HUD |
| `PANEL` / `PANEL_2` | `#0b1424` / `#111d31` | Ventanas / tarjetas |
| `LINE` / `BORDER` | `#1e3049` / `#2c4566` | Bordes y divisores |
| `CYAN` | `#55dcff` | **Interactivo**: botón principal, selección, foco |
| `ELECTRIC` | `#2f80ff` | Estado presionado o activo del interactivo |
| `TEXT` / `TEXT_DIM` / `TEXT_MUTED` | `#eaf3ff` / `#a3b7d0` / `#7186a3` | Jerarquía de texto |
| `GOLD` / `AMBER` | `#ffc04d` / `#ff9e3d` | **Mejoras, compras y recompensas** (botones dorados) |
| `GREEN` | `#4fe3a1` | Confirmación, estado positivo, aumento de recursos |
| `RED` | `#ff5c72` | Peligro, daño, alerta, recurso faltante |
| `PURPLE` | `#a884ff` | **Excepcional**: Materia Oscura, tecnología especial, premium |

Reglas:
- No se usan más de dos acentos por ventana.
- El dorado nunca indica navegación. El cian nunca indica una compra.

## 3. Tipografía

| Rol | Fuente | Tamaño (lienzo 1280×720) |
|---|---|---|
| Título de ventana o pantalla | Orbitron 650 | 20–26 |
| Encabezado de sección | Exo 2 Bold | 17–20 |
| Texto | Exo 2 Medium | 15–17 |
| Etiqueta, detalle | Exo 2 SemiBold | **13 como mínimo** (`UI.MIN_FONT`) |
| Número de recurso | Exo 2 SemiBold | 15–16 |

`UI.label()` sube a 13 px cualquier tamaño menor, para que se pueda leer en un teléfono.

## 4. Forma y espaciado

- **Chaflán:** las esquinas superior izquierda e inferior derecha se cortan en diagonal (`UI.CUT` = 10 px en ventanas y tarjetas, `UI.CUT_S` = 5 px en botones y chips). Las otras dos esquinas llevan un chaflán de 2 px. Es la firma visual de Galactum: con `StyleBoxFlat.corner_detail = 1` no cuesta texturas.
- **Espaciado:** escala de 4 px (`SP_XS 4 · SP_S 8 · SP_M 12 · SP_L 16 · SP_XL 24`).
- **Anidación:** como máximo dos cajas (ventana, luego tarjeta). Dentro de una tarjeta se usan separadores y espacio, no otra caja.
- **Acento:** cada ventana tiene una sola línea luminosa superior, más los cortes de esquina dibujados (`window.gd`). Las tarjetas resaltadas (`CardHi`, `CardGold`, `CardRed`, `CardViolet`) llevan el acento en el borde superior.

## 5. Componentes (variaciones del tema)

| Variación | Tipo | Uso |
|---|---|---|
| `GameWindow` | PanelContainer | Ventana modal (la aplica `window.gd`) |
| `WindowHeader` | PanelContainer | Banda de título de la ventana |
| `Card` / `CardHi` / `CardGold` / `CardRed` / `CardViolet` | PanelContainer | Tarjetas neutral, seleccionada, mejora o recompensa, peligro, especial |
| `Chip` / `HudCard` | PanelContainer | Cápsulas del HUD |
| `TopBar` / `Dock` | PanelContainer | Barra de recursos / barra de navegación inferior |
| `Button` | Button | Secundario |
| `PrimaryButton` | Button | Acción principal (relleno cian) |
| `GoldButton` | Button | Mejorar, comprar, reclamar (relleno dorado) |
| `GreenButton` / `DangerButton` | Button | Confirmación / acción peligrosa (tonales) |
| `GhostButton` | Button | Terciario y botones de icono |
| `TabButton` | Button | Pestañas y filtros |
| `NavButton` | Button | Botones de la barra inferior y de los accesos destacados |

Estados de los botones:
- *hover*: se aclaran y el borde toma el color del acento.
- *pressed*: el contenido baja 2 px y se oscurece.
- *disabled*: azul apagado.
- `Motion.press()` añade una compresión a escala 0.96.

## 6. Movimiento (`ui/motion.gd`)

| Token | Duración | Uso |
|---|---|---|
| `FAST` | 0.10 s | Pulsar, hover |
| `MED` | 0.18 s | Abrir o cerrar ventanas, avisos |
| `SLOW` | 0.32 s | Recompensas, desbloqueos, progreso |

Funciones disponibles: `pop_in`, `fade_in`, `press`, `pulse`, `flash`, `stagger`, `bar_to`.

Si la opción **Animaciones reducidas** está activa (Menú, luego Interfaz, guardada en `user://settings.cfg` como `ui/reduce_motion`):
- todas las duraciones pasan a 0;
- los pulsos permanentes, como la alerta de ataque, se vuelven estáticos.

Reglas:
- Ninguna animación retrasa una acción frecuente: los botones responden en el mismo cuadro.
- No hay animaciones infinitas fuera de alertas reales.
- No se aplica desenfoque en tiempo real porque es costoso en Android. Las ventanas usan un oscurecido plano.

## 7. Rendimiento

- Los estilos son `StyleBoxFlat` compartidos por el tema, sin texturas de 9-slice.
- Los iconos son SVG ya existentes en `assets/icons`, importados a su tamaño.
- Los decorados de las ventanas se dibujan una vez en `_draw()`, sin nodos extra.
- El HUD solo reconstruye nodos cuando cambia su firma de datos. Los valores se actualizan en el mismo Label.

## 8. Estado

El estado detallado está en [UI_REWORK_INFORME.md](UI_REWORK_INFORME.md).
