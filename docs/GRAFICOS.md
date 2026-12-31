# Técnicas gráficas

El juego apunta a teléfonos con OpenGL ES 3.0 (renderizador Compatibility), sin recursos externos: todo se genera al arrancar. Cada técnica se aceptó si mejora algo que la cámara muestra y si el renderizador la admite a un costo razonable.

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
| Faster 3D models | Una malla por jugador, decorado fusionado por material, público con menos triángulos | `_merge_static()` |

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
| Real models | Escaneos o modelos externos traen licencias y peso; el juego genera todo |
| Blender | Agregaría archivos binarios para algo que hoy se genera en código |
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
