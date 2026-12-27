# Solstice 1.0 • Minecraft Java 26.4.1

Solstice is a client-side Fabric mod for Minecraft's Vulkan renderer. It adds layered clouds, volumetric light and fog, animated water, soft shadows and film controls. 

**[Download the 1.0 mod](dist/Solstice-1.0.0-rain%2B26.4.1.jar?raw=true)** · [SHA-256 checksum](dist/SHA256SUMS) · [Build from source](#local-verification-and-build)

Close Minecraft and put the JAR in the instance's `minecraft/mods` folder. Remove older Solstice JARs from that folder first. Use Fabric Loader 0.20.1 or later, Java 25 and the Vulkan backend. Keep Sodium 0.9.4 for Minecraft 26.4 installed separately to match the tested setup.

Launch the **26.4.1** Fabric instance in Prism. Enter the Overworld, close chat and press **O**. Changes preview live. The menu leaves the game running, so stand somewhere safe. **Done** or **Esc** saves your choices to `config/solstice.properties`.

## Screenshots

In-game screenshots captured with Solstice 1.0 rain on Minecraft 26.4.1.\n\n![Rain](screenshots/1.0-rain-storm.jpg)\n\n![Daylight](screenshots/1.0-rain-day.jpg)\n\n![Night](screenshots/1.0-rain-night.jpg)\n\n![Underwater](screenshots/1.0-rain-under.jpg)\n\n![Valley fog](screenshots/1.0-rain-fog.jpg)\n\n![Rainy shore](screenshots/1.0-rain-shore.jpg)

[Browse all screenshots](screenshots/)

## New in 1.0

- **Indirect light.** Sunlit ground and walls pass light and colour on to their surroundings. The sun's shadow map doubles as a list of sunlit surfaces, so a sun patch lights a room even when it is behind you. No rays are traced through the world.
- **Lamps** fall off with the square of the distance, light the faces turned towards them and are blocked by walls. The game's own block light tells what is in between.
- **Rooms** receive the sun at full strength through windows, and daylight fades slowly towards the back. Slabs and stairs used as roofs no longer let sunlight through.
- **Shadows** follow exact block outlines, are darker, and continue past 40 blocks for objects on the screen.
- **Film grain** resembles 1960s stock: soft clumps, 24 patterns a second, strongest in dim areas. Lens → Film & light → Film grain sets the amount.
- **Sky and water.** Many more stars, meteors, relit photographic clouds, a rainbow after rain and steeper night waves.
- **Lens.** Sharpening, flare, dust, raindrops and underwater sway.

Not yet tested in the game. The build passes `check.py` and all shaders compile for Vulkan offline.

## Matching the river and night views

The new **Natural** grade uses cooler shade and a soft highlight rolloff. Saturation starts at 78%. Daytime mist gathers behind the first row of trees. At night the sky turns slate blue above a pale horizon, with dark silhouettes and warm lamps. Existing settings load automatically. On the first load from an older config, sliders matching old preset values move to the new defaults. That can include a manually chosen value if it exactly matched a former default. Choose **Cinematic** only if you want to replace all settings.

| In-world control | Starting point | What it does |
| --- | --- | --- |
| Water → Water style | SEUS PTGI | Press to cycle through Solstice, SEUS Renewed and SEUS PTGI. The style changes live. |
| Diving → Dive scatter | 75% | Strength of refracted shaft light beneath the surface. Look up to see the moving sky through the water. Diving rays, Water fog and Water clarity are separate. |
| Lighting → Dynamic lights | 88% | Up to three moving sources. Luminous items in either hand get priority, followed by nearby dropped items. Try a torch and a soul lantern. |
| Shadows → Player shadow | 94% | Casts a moving sunlight shadow of your local player, including stride and crouch. |
| Sky → HDRI sky | 55% | Blends the photographed upper sky with the animated atmosphere in clear daylight. Zero uses the procedural sky alone. |
| Sky → Night horizon | 94% | Controls the glow behind clouds and its reflection in water. |
| Volumes → Beam contrast | 78% | Separates bright shafts from surrounding mist. Haze starts at 85% and Light shafts at 96%. |

The two SEUS styles adapt the six wave bands, folded ridges, surface normals and absorption from the supplied SEUS Renewed v1.0.1 and SEUS PTGI HRR 3 shaders by Sonic Ether (Cody Darr). Renewed has broader ripples and more diffuse water. PTGI has finer crests and a clearer bed. Both use procedural noise, bounded parallax, Solstice lighting and screen-space reflections. The PTGI label describes the water style. This build does not run the PTGI path tracer.

The sky uses [Kloofendal 48d Partly Cloudy (Pure Sky)](https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky) by Greg Zaal and Jarod Guest, from [Poly Haven under CC0](https://polyhaven.com/license). The upper hemisphere is packed as a 1024 × 256 logarithmic radiance texture with a shared exponent. A mask suppresses the photographed sun. The game sun, moving cloud shadows, stars and weather follow the world clock. The asset ships inside the mod and needs no network connection.

## Film and light

Press **O → Lens → Film & light**. The two tabs change the look live. **Bypass effects** temporarily disables the film and light effects so you can compare lighting in the same scene. Press **Show effects** or exit to resume. **Reset this tab** restores only the controls on that tab.

| Tab | Control | Cinematic | What changes |
| --- | --- | --- | --- |
| Light | Golden light | 12% | Warms direct sun and sunlit midtones, with a gentler change in mist. Set to zero to remove this extra warmth. |
| Light | Distance mist | 93% | Builds layered haze beyond the first few trees. Volumes → Haze controls all air, including this mist. |
| Light | Sunlit dust | 33% | Tiny airborne particles catch sunlight near the camera. They fade in rain, shade and low light. |
| Light | Canopy shade | 79% | Darkens gaps in the canopy and the ground beneath trees. Uses the cast shadow and shadow depth settings. |
| Film | Soft focus | 20% | Softens textures most strongly on bright days. Set to zero for the sharpest terrain. |
| Film | Diffusion | 38% | Spreads light around highlights and reduces bright surface clipping. Bloom remains independently adjustable in Weather. |
| Film | Film grain | 40% | Adds coarse, moving grain like 1960s film, strongest in dim areas. Set to zero for clean stills. |
| Film | Grain size | 1.00 px | Changes the size of the grain from one to three times its base size. The base follows the window height. |
| Film | Chromatic aberration | 42% | Adds subtle radial colour separation near the corners. The image centre stays aligned. |

The default preserves blue skies, shaded greens and clear water. Direct light and fog respond to weather. The colour grade follows solar elevation, so the existing sunset, rain and night looks still take over. **Grade → Color grading → Auto → Day warmth** and **Grade → Warmth** are the earlier colour controls. **Golden light** adjusts the extra daylight treatment. The menu and HUD remain sharp.

## Water and evening

- **Camera → Tone map** starts on **Kappa** with a fresh configuration. Press to cycle Kappa → SEUS → ACES. Explicitly saved choices take priority.
- **Lens → Vignette** gives the corners a soft falloff of about one fifth of a stop at 24%. **Motion blur** uses a 27% shutter in Cinematic. Set either to zero to switch it off.
- **Water → Clear shallows** (94%) lets the riverbed and plants show through and reduces sky reflections when looking down. **Calm water** (83%) softens the swell while retaining fine ripples. Rain brings back more chop. Use **Diving → Water clarity** to adjust how far you see into deeper water.
- **Grade → Color grading → Auto → Rose dusk** (96%) sets the evening cloud colour, the violet mist and the tint in dark areas. Try clear weather around 12,500–13,000 ticks. This lighting effect fades out as night arrives and leaves sunrise separate. It stays active during grade comparisons. Set it to zero for the previous evening palette.

## Color grading

Press **O → Grade → Color grading**. The compact panel leaves the right side of the scene visible. Press **Look** to cycle through seven choices. It keeps your adjustments on all three tabs. **Natural at 82%** is the default.

| Look | Result |
| --- | --- |
| Natural | Cool shade, muted greens and a gentle shoulder on sunlit whites |
| Neutral | No preset tint. Set Auto grade to 0% for a fixed neutral grade |
| Amber | Warm highlights, golden midtones and cooler shadows |
| Coast | Turquoise water, cooler greens and gently lifted blacks |
| Alpine | Stronger contrast and deep forest greens |
| Dusk | Rose highlights and violet shadows |
| Silver | Monochrome at 100% strength with Tint and the three zone tints at zero |

**Color** controls the strength of the whole grade. Use **Tint** to shift toward green on the left or magenta on the right. **Black fade** lifts the darkest areas. **Greens** shifts greens toward emerald or yellow. **Blues** shifts blues toward indigo or cyan. These sliders affect matching colors throughout the image, including terrain and light.

**Toning** gives shadows, midtones and highlights independent hue and tint controls. Pick a hue using the swatch, then increase its tint from 0% to see it. Try 200° at 20% in the shadows and 44° at 15% in the highlights.

**Auto** follows the sun and weather. **Auto grade** starts at 85%. **Sunset warmth** (82%) adds gold at sunrise and sunset. **Day warmth** (20%) and **Day contrast** (65%) target clear daylight. **Night cooling** (18%) gives moonlight a subtle cool tint. **Rain cooling** (80%) softens colors and cools the scene as storms build. Warm lanterns keep their color. The change is gentler indoors and underwater. Silver skips the automatic tint. Set Auto grade to 0% to keep the selected look fixed while the fog and lighting continue to change.

**Show original** temporarily bypasses the grade. **Show grade** restores it. Closing the menu returns to the selected grade. Set **Grade strength** to 0% and press **Done** to keep grading off. **Reset** in this panel restores only the 19 grading controls. The main Cinematic, Balanced and Light presets reset all settings.

With SEUS or ACES, **O → Camera → Daylight AgX** blends the AgX curve from your local IterationT pack into clear daylight. The default 86% mix reaches its maximum outdoors with the sun high. It fades as the sun drops, the weather turns or you move inside. The base SEUS or ACES operator remains active at night and underwater. Set Daylight AgX to 0% for the base operator all day. At 100% in full daylight the AgX stage uses the 13-stop range, 2.3 input gain, 18% middle grey and blue correction from IterationT. Solstice exposure, lighting and final grading still shape the image.

Color grading runs after tone mapping and before dithering. The Daylight AgX slider is independent of the grade preview. Automatic grading also adjusts white balance before tone mapping. Menus and the HUD keep their usual colors.

## Clouds and god rays

Press **O → Sky → Cloud layers**. Each slider controls coverage independently. Set a layer to zero to hide it. All three use a common Cloud cover control on the Sky page. For a clear view of the layers, start with Cinematic or Balanced. Light uses a simplified middle layer at zero Cloud depth.

| Layer | Default | Appearance |
| --- | --- | --- |
| Low clouds | 36% | Fast-moving, broken stratus around peaks |
| Mid clouds | 54% | Larger cumulus with shaded bases, billowing tops and bright edges |
| High clouds | 56% | Thin, wind-stretched cirrus above the main cloud deck |

Cloud height (48%) raises or lowers the three decks together. Cloud speed (50%) scales their different drift speeds. At 0% cloud motion stops. Reset layers restores the seven sliders in this panel.

- **Cloud contrast** (80%) controls the difference between shaded cloud bases and bright rims. The shader estimates overhead sky light and sunlight separately, using a rounded shape at several scales to form billows.
- **Cloud shafts** (83%) controls the extra shafts under broken cloud. The effect follows the same shadows as the ground and uses the visible distance to avoid drawing distant beams on nearby objects. Try looking toward the sun below a gap in the middle layer. Solid overcast and an empty sky produce fewer beams.

- **Shadows → Cloud shadows** (84%) controls the moving shadows cast on exposed surfaces. The light map estimates how much sunlight gets through each of the three layers. Its reach fades near the edge of a 576-block-wide area in light space and near the horizon.
- **Volumes → Light shafts** controls sunlight through gaps in clouds and trees. For strong shafts look toward a low sun through broken cover. Set Haze and Volume quality above zero. The most prominent rays appear when the light source is in view. Fine leaf gaps use screen-space estimates, which can change near the edges of the screen.
- **Lighting → Moon shafts** (36%) adds fainter shafts at night. Adjust **Camera → Night darkness** (78%) separately. Reduce it to see more detail outdoors. Warm lamps and bright reflections retain more light. The 42% Night cooling default from 0.8 and the earlier 71% default are reduced to 18% on first load. Custom values matching those defaults also migrate.
- **Lens → Stars** (17%) controls star density. The three scales of stars fade near the horizon and moon and disappear behind thick cloud. Zero hides the star field and the Milky Way.

## Atmospheric fog

The same air extends across mountains, sky and clouds. Haze thins with altitude, gathers in low areas and catches the light from the sun, moon and nearby lamps. Rain and thunder thicken the fog. Some mist lingers as the ground dries. The weather signal covers the whole world, so dry biomes can also look overcast during a storm. Underwater views use the separate Diving settings.

- **O → Volumes** controls overall Haze. Raise **Fog height** (49%) to carry more mist up the slopes, or lower it to keep mist in valleys. **Weather fog** (72%) adjusts the extra fog from rain and thunder. **Mist patches** adds drifting banks of fog. Set Volume quality above zero for these and the most detailed lighting.
- **O → Sky** controls **Sky haze** (70%) over long views and reflections. **O → Lighting → Lamp mist** (68%) controls how much nearby colored lights glow in the air. This glow depends on Haze and Light color and can bleed through thin walls.
- **O → Detail → Valley fog** (82%) intensifies low mist at sunrise. It thins as the sun climbs. **Fog level** (42%) sets its center near Y 79 by default, adjustable between Y 60 and 106. This layer follows world height. Higher basins may need a higher setting. Haze scales all of the air effects.

## Rain, water and shadows

- **Falling rain** is drawn by the shader as drops that stand in the world. They slant in the wind, stop at roofs and treetops, and glow near lamps. **Rain sheen** sets the strength of the drops, the damp ground and the wet walls. Dry biomes get none.
- **Wet surfaces.** Water collects in puddles with a damp shore. Drops leave spreading rings on puddles and lakes. Exposed walls darken and carry thin streams, and ground below trees turns damp.
- **Rain puddles** form over roughly ten seconds of steady rain. In Weather, use **Puddles** to change coverage, **Drying time** to set how long a saturated surface takes to dry once the weather clears, and **Ripples** to change the impact rings. The Cinematic defaults are 88%, 120 seconds and 75%. Set Puddles to zero for wet ground alone. Set Rain sheen to zero as well for dry ground.
- **Water** now uses one travelling swell for surface height and reflection normals. Wind bends the shorter crests. Shallow water lets more of the bed show through while deep water takes on a blue-green tint. Refraction bends the view according to depth and distance, with less colour fringing along the shore.
- **Shadows** has a new **Shadow depth** slider that controls the remaining skylight in cast shadows. Cinematic uses 98% Cast shadows, 27% PCSS softness and 74% Shadow depth. Reducing softness sharpens the edges. Raising depth darkens the interior.
- **Grade** now has **Warmth**, set to 32% in Cinematic. It warms midtones before tone mapping with a lighter touch on deep blues, bright whites, moonlight and underwater views. Zero removes the added white balance.

## Getting the look

**Kappa uses its own response at dusk and night.** In clear daylight it hands over to a neutral AgX camera curve. The Daylight AgX control is disabled for this mode. On Grade, use **SEUS curve** to control when bright colours begin to soften. The Cinematic preset uses **3.40** for gentler highlights. Set **5.00** to match the curve setting in your copy of SEUS Renewed 1.0.1. SEUS curve is enabled only in SEUS mode. Exposure, bloom, sky and light are calibrated to Solstice, so the complete image will differ from SEUS.

Existing settings load automatically. The new shadow pair replaces the previous preset values only when both still match an old preset. A customised pair stays unchanged. As in 0.4, old ACES blend settings give way to the tone map selector and legacy bloom and caustics defaults migrate on load. Pressing a preset button replaces all settings. Use **Effects** for an instant comparison or **Water** to switch the water effects separately.

| Page | Controls |
| --- | --- |
| Camera | Exposure, Contrast, Saturation, Tone map, Night darkness, Daylight AgX |
| Grade | SEUS curve, Auto exposure, Vibrance, Clarity, Warmth, Color grading |
| Lens | Vignette, Sun glare, Halation, Depth of field, Stars, Motion blur, Film & light |
| Lighting | Sunlight, Bounce light, Leaf scatter, Torch warmth, Lamp mist, Moon shafts, Dynamic lights |
| Shadows | Cast shadows, PCSS softness, Shadow reach, Ambient occlusion, Shadow depth, Cloud shadows, Player shadow |
| Sky | Cloud cover, Cloud detail, Cloud depth, Sky intensity, Sky haze, HDRI sky, Night horizon, Cloud layers |
| Volumes | Haze, Light shafts, Volume quality, Mist patches, Fog height, Weather fog, Beam contrast |
| Water | Wave height, Swell, Reflections, Refraction, Clear shallows, Calm water, Water style |
| Diving | Water clarity, Caustics, Water fog, Diving rays, Dive scatter |
| Waves | Wave speed, Wind chop, Sun glitter, Caustic blur |
| Weather | Rain sheen, Ripples, Puddles, Drying time, Sun scatter, Bloom |
| Detail | Anisotropy, Land scatter, Light color, Light radius, Valley fog, Fog level |

## Camera tips

- **River at sunset** • Keep Reflections above 55% for screen-space reflections. Lower Wind chop for still water. Turn down Sun glare if you want to see the solar disk more clearly.
- **Torchlight** • Bloom controls the total light spread. Halation adds warm light along the dark sides of bright edges. Sun glare also controls horizontal streaks near bright lamps.
- **Close-ups** • Depth of field starts off. Point the centre at a subject a few blocks away, then try 35–55% blur for a soft background. Focus follows the centre of the frame. Transparent edges, thin objects and sudden depth changes can give imperfect focus.
- **Changing light** • Auto exposure reads the current view with extra weight near the centre. It has no frame history. For a fixed exposure while filming, set it to zero. Vibrance lifts muted colours selectively. Clarity brings out small surface details.
- **Preset choices** • Cinematic uses the most detailed clouds and reflections. Balanced and Light reduce some effects. Terrain anisotropy follows the game at its lowest setting, then offers 2×, 4×, 8× and 16×, limited by hardware.

## Image processing

Kappa mode adapts the default ACES_AP1_SRGB operator from RRe36’s Kappa v5.3. It uses AP1 film shaping, gamut compression, the white-normalised spline and sRGB output. Solstice has its own metering, low-light compensation and colour grade. Its glow response is approximate. The shader does not load Kappa textures or require a shader pack.

The SEUS option uses the cone coupling and power compression from Sonic Ether's SEUS Renewed 1.0.1, by Cody Darr. Solstice evaluates the same operator algebraically with a tunable exponent. The exposure and grading pipeline is specific to this mod. Kappa 5.3 inspired the cloud height profiles, erosion, scattering, low-light colour response, selective vibrance and glare. The build references no external pack at runtime. 

The thirteen passes calculate cloud shadows, render the sky, gather and smooth indirect light, integrate light shafts in four distance ranges, composite the world, resolve edges, camera motion and optional focus, compute diffusion and gather highlights at three sizes, measure exposure and solar visibility, then apply lens effects and the display transform. The water shader estimates cloud transmission along the light direction to dim sun and moon glints under clouds. The shader estimates shafts through gaps in the landscape and softens glare when the sun moves behind terrain or clouds. Moonlight and twilight use separate colours.

## Rendering and limits

- The lens filter and light diffusion work in screen space. Very fine edges can soften against the sky. Film grain changes over time. Dust is a procedural approximation limited to about nine blocks from the camera, with visibility based on the local light and cloud maps.

- Motion blur follows camera movement and rotation. It reprojects scene depth through the last camera transform and rejects samples at large depth changes. The sky uses rotation alone. The effect skips menus, pauses, jumps in camera position and sharp camera cuts. Moving mobs have no independent motion vectors. The HUD stays sharp. Thin edges can remain sharper than their surroundings during quick turns.

- Puddles are a visual layer. They use the highest rain-exposed surface in each nearby column, including full opaque blocks and dirt paths. Sand, gravel and dirt retain less water. Slabs, stairs, leaves, snow and ice are excluded. The effect fades near the edge of the local survey. Wetness resets when the client changes worlds or dimensions. It never writes to the world.
- The surface combines animated swells, wind and rain ripples, angle-dependent Fresnel reflections, depth-dependent absorption, highlights and depth-checked refraction. Screen-space reflections use visible geometry and fall back to nearby terrain colours and sky near the screen edges. Fine details can disappear as the camera turns.
- PCSS uses a blocker search and variable filter width for softer shadows with distance from the caster. The local shadow map covers an 80 × 80 block area around the camera and approximates blocks and foliage. Complex shapes can cast simplified shadows. The player uses a separate six-part shadow approximation. Equipment and other entities are omitted. The shadow is hidden while swimming, sleeping, gliding, invisible or in spectator mode.
- Bounced sunlight comes from the local shadow map, about 40 blocks around the camera, including surfaces outside the frame. Bounce from lamps and ambient occlusion use screen depth and colours only. Light can bleed through thin walls. Leaf scattering approximates light transmitted through backlit foliage.
- Ray-marched clouds, fog and light shafts use adjustable sampling. Underwater, coloured fog and sunlight change with distance. Bloom spreads light from bright and emissive areas.
- Coloured light is estimated from up to 128 nearby emissive blocks. Each local region uses its four strongest sources and the game's own block light to approximate visibility. Moving lights use distance and surface orientation. They can bleed through thin walls. They are visual only and never affect game light levels or mob spawning. The colour choices include amber lanterns, cyan soul fire and mint sea lanterns.
- Tested with [Sodium 0.9.4 for Fabric](https://modrinth.com/mod/sodium/version/Q5eO2uNw) and vanilla textures. The Sodium adapter targets this specific version. Keep Sodium as a separate mod. The Nether and End keep vanilla rendering. Other renderers and resource packs are untested.

## Installation and rollback

Use one Solstice version in `minecraft/mods`. Keep Sodium 0.9.4 for Fabric 26.4 installed separately for the tested configuration. The client uses Minecraft's built-in Vulkan backend. No extra shader loader is needed.

Close Minecraft before rolling back. Move `Solstice-1.0.0+26.4.1.jar` outside the mods folder and put back [0.12.0](dist/Solstice-0.12.0%2B26.4.1.jar?raw=true). The rollback files and settings stay outside this repository. To restore the original settings too, back up your current config and copy the saved `solstice.properties` to `minecraft/config`. Leave Sodium in place.

## Local verification and build

Version 0.12 was tested in an isolated 26.4.1 Fabric 0.20.1 single-player world with Sodium 0.9.4, Java 25 and Vulkan via MoltenVK on Apple M1. The tests covered day and night grading, mist, sunset, rain, held and dropped lights, player shadow, the water style selector, lens settings and underwater views. Improved Transparency was off during testing. No performance benchmark was run for 0.12.

From the repository root on Apple Silicon run `python3 build.py`, followed by `python3 check.py`. Use the 26.4.1 libraries and metadata from Prism with Fabric Loader 0.20.1 and LWJGL 3.4.3-mojang. The build uses ElyPrismLauncher's java-runtime-epsilon by default. Set `PRISM_DIR` to change the Prism data folder or `SOLSTICE_JDK` to point to a JDK 25 home. The checks cover the render graph, settings, lens kernel weights, projected cloud coordinates, buffer size, wetness timing, packed surface data, HDRI channels, settings migration, CPU comparisons of the Kappa spline, AgX and Renewed curves with their local references and JAR contents. No game files or launch credentials are included in the source.
