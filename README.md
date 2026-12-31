# Free Football ⚽

Juego original de fútbol 3D para Android. Partidos libres contra la IA, sin desafíos prefijados, publicidad, cuentas, compras ni conexión a Internet.

## Jugar

- Elegí el nombre de tus dos equipos y uno de los cuatro pares de camisetas.
- Los 22 jugadores se mueven y defienden por sí mismos.
- Cuando tu equipo tiene la pelota, aparece **TU JUGADA** y se ralentiza el tiempo: poco si tenés espacio, para que tus compañeros se desmarquen, y casi del todo si te marcan de cerca o mientras dibujás. Tocá un destino o dibujá con el dedo la trayectoria de un pase o remate. Soltá para ejecutar. Un trazo curvo aplica efecto; un trazo lento va al ras y uno rápido, como un latigazo, se eleva (el trazo cambia de color y dice **Raso** o **Elevado**). Se juega en vertical u horizontal: girá el teléfono.
- **Mano a mano:** cuando un rival te encara (o vos a él) el juego espera y cada uno elige una acción, como en piedra, papel o tijera. Amague gana a Barrida, Caño gana a Aguantar y Autopase gana a Quite; cada una pierde con otra y empata con la tercera (pelota suelta).
- **Definición de primera:** si un centro elevado le llega a un compañero cerca del arco, podés cabecear, hacer una volea o una chilena dibujando el tiro antes de que baje la pelota. En los tiros libres cercanos hay barrera y en los córners el área se llena.
- El partido sigue con dos tiempos de 45 minutos simulados, marcador, goles, laterales, córners, saques de arco, tiros libres, penales y fuera de juego simplificado.
- Elegí el clima (**Estadio al anochecer, Día, Atardecer, Noche o Lluvia**) en el menú y la calidad gráfica (**Bajo, Medio, Alto**) en la pausa. Si el teléfono no llega a unos 40 cuadros por segundo, la calidad baja sola.
- Los goles tienen festejo, con la red en movimiento; un toque lo saltea.
- La cámara sigue al jugador o la pelota desde una perspectiva elevada detrás de la jugada. Incluye minimapa y menú de pausa.

## Instalación

[Último APK publicado](https://github.com/berserkwarwolf/free-football/releases/latest) (cuando haya un build aprobado) · [Compilaciones y resultados](https://github.com/berserkwarwolf/free-football/actions)

El APK se puede instalar manualmente en Android compatible con Godot/OpenGL ES 3.0. No se publica en Play Store. Ver [ANDROID.md](docs/ANDROID.md) para compilación, firma y actualizaciones.

## Desarrollo

Godot 4.8 estable, renderizador Compatibility, escenas y recursos propios, casi todos generados en código. Los jugadores se modelan en Blender con `arte/generar.sh`. Abrir `project.godot` en Godot. En PC se puede jugar con el mouse; Escape abre la pausa.

```sh
GODOT=godot bash ci/run-tests.sh
```

| Componente | Archivo |
|---|---|
| Simulación, IA y reglas | `scripts/match.gd` |
| Estadio, césped, tribunas y cámara | `scripts/world.gd` |
| Esqueleto, animaciones y pintura del jugador | `scripts/player_model.gd` |
| Modelos de los jugadores y cómo rehacerlos | `models/`, `arte/` |
| Estadio cerrado, humo y mechones de pasto | `scripts/arena.gd` |
| Cielo, montañas, luz, niebla y lluvia | `scripts/atmosphere.gd` |
| Red de los arcos (tela Verlet) | `scripts/goal_net.gd` |
| Partículas y estela de la pelota | `scripts/match_effects.gd` |
| Controles táctiles y HUD | `scripts/main.gd`, `scripts/gesture_overlay.gd` |
| Sonidos originales sintetizados | `scripts/match_sounds.gd` |
| Exportación, pruebas y publicación | `.github/workflows/android.yml`, `ci/` |

Qué técnicas gráficas se usan, cuáles se descartaron y por qué: [GRAFICOS.md](docs/GRAFICOS.md).

## Alcance de la versión 0.1

Primera versión jugable, con estética pintada, futbolistas modelados, césped y estadio procedurales. No pretende ser una simulación fotorrealista, ni una reproducción de otro juego. IA, física, animaciones, árbitro y reglas son aproximaciones destinadas a un partido arcade accesible. No hay planteles reales, sustituciones, tarjetas, lesiones, multijugador ni compras. La validación del rendimiento y la comodidad de juego en un teléfono real queda pendiente de pruebas en dispositivos.

El workflow genera un APK de desarrollo firmado; mientras no se configure una clave privada persistente en los Secrets del repositorio, cada compilación tendrá una firma distinta (Android puede exigir una instalación nueva). No guardar claves privadas en el repositorio público.
