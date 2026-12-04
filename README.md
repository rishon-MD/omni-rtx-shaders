# OmniRTX

![OmniRTX Showcase](assets/preview.png)

> **Made by Rishon.** Anyone can grab this, tweak it, and ship it in personal, indie, or AAA projects — just please leave credit.

[![Follow on Instagram](https://img.shields.io/badge/Instagram-abricus__games-E4405F?style=for-the-badge&logo=instagram&logoColor=white)](https://www.instagram.com/abricus_games/)
[![Check out CurseForge](https://img.shields.io/badge/CurseForge-abricus__games-F16436?style=for-the-badge&logo=curseforge&logoColor=white)](https://www.curseforge.com/members/abricus_games/projects)

---

### What this actually is

I got tired of seeing "RTX shader" repos that only run inside one super-specific Unreal sample project and break the second you try to pull the math into your own game or drop it on an older DX11 title.

So I split the lighting math into clean, portable pieces you can actually use:

- **Want RT-style bounce lighting & wet puddle reflections in almost *any* existing PC game?** Drop [`reshade/OmniRTX_Universal.fx`](reshade/OmniRTX_Universal.fx) into ReShade. It reconstructs view-space normals from the depth buffer, marches cosine + glossy rays with R2 quasi-random jitter, clamps fireflies softly instead of blowing out bloom, and runs a depth/normal-aware denoise pass.
- **Building a custom DX12 / Vulkan / DXR renderer?** Grab the `core/` files. You get Heitz 2018 GGX VNDF importance sampling (way less noise on rough metals at grazing angles), a ReSTIR-style weighted reservoir helper, and a variance-guided SVGF A-Trous spatial filter.
- **Working in Unreal Engine 5, Unity (URP/HDRP), or Godot 4?** Check `adapters/` for drop-in `.usf`, `.hlsl`, and `.gdshader` starting points wired to each engine's depth/normal buffers.

---

### Folder map

```text
core/
  OmniRTX_Sampling.hlsli    -> PCG RNG, R2 sequence, Frisvad ONB, GGX VNDF
  OmniRTX_BRDF.hlsli        -> Cook-Torrance GGX, Smith G2, ACES Filmic
  OmniRTX_Reservoir.hlsli   -> ReSTIR DI/GI reservoir update & neighbor merge
  OmniRTX_Denoiser.hlsli    -> Edge-stopping SVGF A-Trous wavelet pass
  OmniRTX_Core.glsl         -> GLSL 460 / Vulkan equivalent
reshade/
  OmniRTX_Universal.fx      -> Plug-and-play ReShade shader (DX9–DX12 / OGL / Vulkan)
adapters/
  unreal/OmniRTX_CustomGI.usf
  unity/OmniRTX_URP_Pass.hlsl
  godot/omni_rtx_gi.gdshader
tools/
  validate_shaders.py       -> Sanity check for braces, #if/#endif guards & metadata
```

---

### Quick setup

**For existing games (ReShade):**
1. Install ReShade on a single-player game with depth buffer access.
2. Drop `reshade/OmniRTX_Universal.fx` into `reshade-shaders/Shaders/`.
3. Hit `Home`, turn on **OmniRTX_Universal**, and start with `Ray Count = 3` for smooth 60+ FPS play or crank it to `10–16` for screenshots.
*(Tip: if bounce lighting looks upside-down or flat, check your ReShade depth preprocessor flags for `UPSIDE_DOWN` / `REVERSED`.)*

**For custom engines:**
```hlsl
#include "core/OmniRTX_Sampling.hlsli"
#include "core/OmniRTX_BRDF.hlsli"
#include "core/OmniRTX_Reservoir.hlsli"
#include "core/OmniRTX_Denoiser.hlsli"
```

Run the quick validator anytime you edit the headers:
```bash
python tools/validate_shaders.py
```

---

### Support & Credits

- **Made by Rishon** — free for anyone to use, fork, and ship. Please keep credit in your README or credits roll.
- Follow **`abricus_games`** on [Instagram](https://www.instagram.com/abricus_games/) for devlogs, shaders, and game-dev experiments.
- Check out **`abricus_games`** on [CurseForge](https://www.curseforge.com/members/abricus_games/projects) for mods and packs.
- MIT License — see [LICENSE](LICENSE).
