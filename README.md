# UltimateArenas

Marcos de arena mejorados para **World of Warcraft 5.4.8** (Mists of Pandaria, `Interface 50400`): abalorios, raciales, disipaciones, rendimientos decrecientes, auras importantes, barra de lanzamiento, avisos y mucho más.

**Autor:** warrinton — Discord: @warrinton

![UltimateArenas en WoW 5.4.8](docs/captura-juego.png)

*Modo de prueba con 3 rivales (diseño Barras), la ventana de configuración en la pestaña General y el aviso "CUIDADO CC HEAL".*

## Descargas
- **UltimateArenas 1.0.0.14:** [descargar zip](https://github.com/supermoko/UltimateArenas/archive/refs/heads/main.zip) · [cómo instalarlo](#instalación)

## Instalación
1. Descarga el addon: **[UltimateArenas (zip)](https://github.com/supermoko/UltimateArenas/archive/refs/heads/main.zip)**.
2. Descomprime el zip. Dentro de la carpeta `UltimateArenas-main` está la carpeta `UltimateArenas`: cópiala en `World of Warcraft/Interface/AddOns/`.
3. Entra al juego y escribe `/uarena` para abrir la configuración.

## Funciones
- **Marcos de arena** para 2 a 5 rivales, con 8 diseños: Barras (Clásico), Gladiuish, Pixelated y varios estilo Blizzard (Arena, Retail, Compact, Tourney, Target).
- **Abalorio PvP y raciales** con su tiempo de reutilización.
- **Disipaciones** usadas por cada rival.
- **Rendimientos decrecientes** (DR) por categoría.
- **Auras importantes** (control, defensivos, ofensivos) sobre el icono de clase.
- **Barra de lanzamiento** de cada rival, con aviso de quién cortó un hechizo.
- **Números de tiempo propios** en los enfriamientos (no necesita OmniCC).
- **Aviso "CUIDADO CC HEAL"** parpadeante con contador cuando tu sanador está bajo control.
- **Escaneo de rivales** antes de empezar la arena (clases y especializaciones), con mensaje configurable solo para ti o para el grupo.
- **Indicadores** de objetivo, foco y a quién apunta tu grupo.
- **Nombres** con color de clase o número de arena, y **fuente de nombres** configurable para nombres en cirílico, griego o con letras de Europa del Este.
- **Perfiles**, con importar y exportar.
- **Modo de prueba** con enemigos de ejemplo. Para mover cualquier pieza: mantén **Ctrl+Mayús** y arrastra.
- Clic izquierdo en un marco: seleccionar. Clic derecho: poner de foco.
- Ventana de configuración propia con pestañas (General, Marcos, Piezas, Lanzamiento, Textos, Indicadores, Rend. decrec., Raciales, Disipaciones, Alertas, Aspecto, Perfiles, Minimapa), botón del minimapa y acceso en Interfaz > AddOns.
- Compatible con Masque (opcional).

## Comandos (`/uarena`, `/uarenas` o `/ultimatearenas`)
| Comando | Qué hace |
|---|---|
| `/uarena` | Abre la configuración |
| `/uarena probar [2-5]` | Muestra enemigos de prueba |
| `/uarena ocultar` | Oculta la prueba |
| `/uarena on` · `off` | Activa o desactiva el addon |
| `/uarena minimap on\|off\|reset` | Botón del minimapa |
| `/uarena version` | Muestra la versión |

Historial de cambios: [CHANGELOG.md](CHANGELOG.md).

## Créditos
- **Autor:** warrinton (Discord: @warrinton).
- **Basado en** [sArena](https://github.com/stako/sArena) de Stako y en [sArena MoP Classic](https://www.curseforge.com/wow/addons/sarena-mop-classic), mantenido por la comunidad PvP. Licencia MIT.
- **Números de enfriamiento:** lógica basada en OmniCC 5.4.3, de Jason Greer y João Cardoso (MIT).
- **Librerías:** LibStub (dominio público), CallbackHandler-1.0 (BSD), LibSharedMedia-3.0 (LGPL v2.1), LibDeflate (zlib) y LibSerialize (MIT).
- **Fuentes:** DejaVu Sans Condensed (licencia DejaVu), PT Sans Narrow (ParaType) y Prototype.
- Detalles en [`UltimateArenas/CREDITS.txt`](UltimateArenas/CREDITS.txt).

World of Warcraft y Blizzard Entertainment son marcas registradas de Blizzard Entertainment, Inc. Este addon no está creado, respaldado ni patrocinado por Blizzard.

## Licencia
MIT: ver [`UltimateArenas/LICENSE.txt`](UltimateArenas/LICENSE.txt). Las librerías y fuentes incluidas conservan sus propias licencias.
