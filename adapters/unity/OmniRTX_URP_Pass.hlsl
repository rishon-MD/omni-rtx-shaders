// OmniRTX_URP_Pass.hlsl
// Unity URP / HDRP include for custom ScriptableRenderFeature ray/screen-space GI passes.
// Made by Rishon — free to use with credit.

#ifndef OMNIRTX_UNITY_URP_HLSL
#define OMNIRTX_UNITY_URP_HLSL

#include "../../core/OmniRTX_Sampling.hlsli"
#include "../../core/OmniRTX_BRDF.hlsli"

// Reconstructs world position from Unity's _CameraDepthTexture and inverse VP matrix.
float3 OmniUnity_ReconstructWorldPos(float2 uv, float rawDepth, float4x4 invViewProj)
{
#if UNITY_REVERSED_Z
    float z = rawDepth;
#else
    float z = rawDepth * 2.0f - 1.0f;
#endif
    float4 clipPos = float4(uv * 2.0f - 1.0f, z, 1.0f);
    float4 worldPos = mul(invViewProj, clipPos);
    return worldPos.xyz / max(1e-6f, worldPos.w);
}

// Computes an indirect glossy reflection ray direction for a Unity GBuffer pixel.
float3 OmniUnity_GenerateGlossyRay(
    float3 worldNormal,
    float3 worldViewDir,
    float  roughness,
    uint2  pixelCoord,
    uint   frameIndex)
{
    uint rng = Omni_InitRng(pixelCoord, frameIndex);
    float2 u = Omni_RandFloat2(rng);
    float3 Ve = Omni_WorldToTangent(normalize(worldViewDir), worldNormal);
    float3 H_ts = Omni_SampleGGXVNDF(Ve, roughness, u);
    float3 H_ws = Omni_TangentToWorld(H_ts, worldNormal);
    return reflect(-normalize(worldViewDir), H_ws);
}

#endif // OMNIRTX_UNITY_URP_HLSL
