// OmniRTX_BRDF.hlsli
// Physically-based Cook-Torrance GGX + energy-compensated diffuse/specular evaluation.
// Made by Rishon — free to use with credit.

#ifndef OMNIRTX_BRDF_HLSLI
#define OMNIRTX_BRDF_HLSLI

#include "OmniRTX_Sampling.hlsli"

struct OmniSurface
{
    float3 albedo;
    float  metallic;
    float  roughness;
    float3 normal;
    float3 emissive;
};

float3 Omni_FresnelSchlick(float cosTheta, float3 F0)
{
    float t = pow(saturate(1.0f - cosTheta), 5.0f);
    return F0 + (1.0f - F0) * t;
}

float Omni_DistributionGGX(float NdotH, float alpha)
{
    float a2 = alpha * alpha;
    float denom = (NdotH * NdotH) * (a2 - 1.0f) + 1.0f;
    return a2 / max(1e-6f, OMNI_PI * denom * denom);
}

// Smith height-correlated masking-shadowing function (Heitz 2014).
float Omni_SmithG2GGX(float NdotV, float NdotL, float alpha)
{
    float a2 = alpha * alpha;
    float lambdaV = NdotL * sqrt(NdotV * NdotV * (1.0f - a2) + a2);
    float lambdaL = NdotV * sqrt(NdotL * NdotL * (1.0f - a2) + a2);
    return 0.5f / max(1e-6f, lambdaV + lambdaL);
}

// Evaluates BRDF * NdotL for a given world-space view vector V and light vector L.
float3 Omni_EvalBRDF(OmniSurface s, float3 V, float3 L)
{
    float NdotL = saturate(dot(s.normal, L));
    float NdotV = max(1e-4f, saturate(dot(s.normal, V)));
    if (NdotL <= 0.0f)
        return float3(0.0f, 0.0f, 0.0f);

    float3 H = normalize(V + L);
    float NdotH = saturate(dot(s.normal, H));
    float VdotH = saturate(dot(V, H));

    float alpha = max(0.001f, s.roughness * s.roughness);
    float3 F0 = lerp(float3(0.04f, 0.04f, 0.04f), s.albedo, s.metallic);

    float3 F = Omni_FresnelSchlick(VdotH, F0);
    float  D = Omni_DistributionGGX(NdotH, alpha);
    float  Vis = Omni_SmithG2GGX(NdotV, NdotL, alpha);

    float3 specular = D * Vis * F;
    float3 kD = (1.0f - F) * (1.0f - s.metallic);
    float3 diffuse = kD * s.albedo * OMNI_INV_PI;

    return (diffuse + specular) * NdotL;
}

// ACES Filmic approximation (Narkowicz 2015) for HDR -> SDR display pass.
float3 Omni_ToneMapACES(float3 x)
{
    const float a = 2.51f;
    const float b = 0.03f;
    const float c = 2.43f;
    const float d = 0.59f;
    const float e = 0.14f;
    return saturate((x * (a * x + b)) / (x * (c * x + d) + e));
}

#endif // OMNIRTX_BRDF_HLSLI
