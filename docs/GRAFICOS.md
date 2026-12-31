# Técnicas gráficas

El juego apunta a teléfonos con OpenGL ES 3.0 (renderizador Compatibility), con casi todo generado al arrancar; solo los jugadores son modelos guardados (`models/`, 1,8 MB). Cada técnica se aceptó si mejora algo que la cámara muestra y si el renderizador la admite a un costo razonable.

## Estilo

La referencia de estética es *Rematch*: luz pintada en dos tonos, sombra violeta, borde cálido, colores plenos y tribuna envuelta en bruma. El tema se mantiene realista: estadio de piedra, banderas, bengalas y futbolistas hombres. No se usan modelos, texturas, escudos ni marcas de ese juego.

| Parte | Cómo se logra | Dónde |
|---|---|---|
| Jugadores | Cuerpo atlético esculpido sobre la malla base de MakeHuman, seis caras con su corte de pelo, ropa con simulación de tela, 4 a 7 niveles de detalle | `arte/jugadores.py`, `models/` |
| Luz pintada | Función `light()` con rampa de dos escalones, sangre en el borde de la sombra y contraluz | `player_model.gd` |
| Camisetas | Triángulos desde un hombro o vivos curvos, según el equipo, en color de acento | `player_model.gd` |
| Estadio cerrado | Segunda bandeja, banderas, arcadas encendidas y destellos en una sola malla con shader | `arena.gd` |
| Pasto | Pinceladas a lo largo del corte y mechones 3D cerca de la cámara | `world.gd`, `arena.gd` |

La malla base y los rasgos de MakeHuman/MPFB son [CC0](https://github.com/makehumancommunity/mpfb2/blob/master/LICENSE.md): los modelos se pueden redistribuir.

Para rehacer los modelos: `BLENDER=... GODOT=... arte/generar.sh` (Blender con el complemento MPFB).

## En uso

| Concepto | Cómo se usa | Dónde |
|---|---|---|
| Procedural noise | Texturas de ruido calculadas una vez y con mipmaps (césped, nubes, roca, telas) | `atmosphere.gd` |
| Domain warping | Crestas de las montañas, nubes y bordes del desgaste del césped | `atmosphere.gd`, `world.gd` |
| Erosion noise | Cada octava se atenúa donde la pendiente es fuerte | `_eroded()` |
| Procedural terrain, displacement | Anillo de montañas con alturas aplicadas a la malla | `_mountains()` |
| Slope-based snow | La nieve depende de altura y pendiente | `MOUNTAIN_SHADER` |
| Procedural instancing, scattered detail | Bosque, público, butacas y lluvia con MultiMesh | `_forest()`, `_multi()` |
| PBR, texturas, normal y roughness map | Relieve y rugosidad del césped; pliegues de las camisetas; superficies mojadas | `GRASS_SHADER`, `player_model.gd` |
| Subsurface scattering | Aproximación con retroiluminación rojiza en la piel y verde en el césped | `BACKLIGHT` |
| Wave shader | Banderas de las tribunas y banderines de córner | `FLAG_SHADER` |
| Sky y skylighting | Cielo procedural que ilumina la escena; el suelo devuelve luz | `SKY_SHADER` |
| Shadow map, soft shadows | Sombra solar en 2 cascadas con borde suave | `atmosphere.gd` |
| Ambient occlusion | Horneada en jugadores y público, disco de contacto y SSAO en Alto | varios |
| Global illumination | Aproximación: un rebote del suelo a través del cielo | `ground` en `PRESETS` |
| Volumetric light | Haces aditivos de las torres, de noche y con lluvia | `BEAM_SHADER` |
| Emissive bloom | Halo de las lámparas; glow del motor en Alto | `HALO_SHADER` |
| Blue hour, alpenglow | Climas Noche y Atardecer | `PRESETS` |
| Volumetric clouds | Capa 2D con densidad y autosombra aproximadas | `SKY_SHADER` |
| Volumetric fog, atmospheric scattering | Bruma por distancia, con el azul que se pierde antes; niebla con lluvia | `MOUNTAIN_SHADER` |
| Surface reflections | Charcos que reflejan el cielo, no a los jugadores | `GRASS_SHADER` |
| Particle system | Pasto al patear, papelitos y lluvia en la GPU | `match_effects.gd` |
| Verlet cloth | Red del arco; duerme hasta que entra la pelota | `goal_net.gd` |
| Character animation | Esqueleto de 13 huesos: carrera, patada, lateral, estirada y festejo | `player_model.gd` |
| Motion blur | Estela solo en la pelota rápida | `trail()` |
| Telephoto compression | Cámara de festejo con lente larga | `_play_goal()` |
| Color grading | Contraste y saturación por clima, en Alto | `PRESETS` |
| Real models, Blender | Futbolistas hechos en Blender con MPFB | `arte/`, `models/` |
| Faster 3D models | Dos mallas por jugador con detalle según distancia, decorado fusionado por material, público con menos triángulos | `_merge_static()` |

## Descartadas

| Concepto | Motivo |
|---|---|
| Wave function collapse | Arma niveles con piezas; acá la cancha y el estadio son fijos |
| Flow maps | Sirven para agua que corre, y no hay |
| HDRI sky | Un archivo pesado para un cielo que ocupa una franja; el procedural cambia con el clima |
| Planar reflections | Obligan a dibujar la escena dos veces |
| Screen space reflections | Godot las admite solo en Forward+ |
| Volumetric fog del motor, SDFGI | Solo en Forward+; se usan las aproximaciones de arriba |
| Depth of field | No está en Compatibility y taparía a los destinatarios del pase |
| Motion blur de pantalla | Caro y perjudica la puntería |
| Motor propio | Rehacer lo que Godot ya resuelve |
| Jolt Physics | La pelota usa una simulación determinista propia, cubierta por pruebas |
| Terrain3D, Voxel Tools | Extensiones nativas para mundos grandes; acá alcanza una malla fija |
| Effekseer | Otra extensión nativa; bastan las partículas de Godot |
| Recast Navigation | Campo abierto, sin obstáculos que rodear |

## Niveles de calidad

| | Bajo | Medio | Alto |
|---|---|---|---|
| Sombras proyectadas | no | sí | sí |
| MSAA | no | 2× | 4× |
| SSAO, glow y color | no | no | sí |
| Gotas de lluvia | 350 | 700 | 1100 |
| Haces de luz | no | sí | sí |
| Mechones de pasto | no | 3000 | 9000 |
| Humo de bengalas | no | sí | sí |
| Error de malla admitido | 4 px | 2 px | 1 px |
