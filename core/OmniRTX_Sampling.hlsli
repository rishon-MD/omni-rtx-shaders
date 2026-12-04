// OmniRTX_Sampling.hlsli
// Portable quasi-random sampling, orthonormal basis, and GGX VNDF importance sampling.
// Made by Rishon — free to use with credit.

#ifndef OMNIRTX_SAMPLING_HLSLI
#define OMNIRTX_SAMPLING_HLSLI

static const float OMNI_PI     = 3.14159265359f;
static const float OMNI_TWO_PI = 6.28318530718f;
static const float OMNI_INV_PI = 0.31830988618f;

// PCG hash for clean per-pixel, per-frame seeding without obvious grid artifacts.
uint Omni_PcgHash(uint v)
{
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

uint Omni_InitRng(uint2 pixelCoord, uint frameIndex)
{
    uint seed = pixelCoord.x + pixelCoord.y * 4096u;
    seed = Omni_PcgHash(seed ^ Omni_PcgHash(frameIndex));
    return seed;
}

float Omni_RandFloat(inout uint state)
{
    state = Omni_PcgHash(state);
    return (float)(state & 0x00FFFFFFu) / 16777216.0f;
}

float2 Omni_RandFloat2(inout uint state)
{
    return float2(Omni_RandFloat(state), Omni_RandFloat(state));
}

// Plastic-constant R2 low-discrepancy sequence (Martin Roberts) with Cranley-Patterson rotation.
float2 Omni_R2Sequence(uint sampleIndex, float2 jitter)
{
    const float a1 = 0.7548776662466927f;
    const float a2 = 0.5698402909980532f;
    return frac(float2(sampleIndex * a1, sampleIndex * a2) + jitter);
}

// Frisvad 2012 branchless orthonormal basis (builds tangent & bitangent from unit normal N).
void Omni_BuildONB(float3 N, out float3 T, out float3 B)
{
    if (N.z < -0.9999999f)
    {
        T = float3(0.0f, -1.0f, 0.0f);
        B = float3(-1.0f, 0.0f, 0.0f);
        return;
    }
    const float a = 1.0f / (1.0f + N.z);
    const float b = -N.x * N.y * a;
    T = float3(1.0f - N.x * N.x * a, b, -N.x);
    B = float3(b, 1.0f - N.y * N.y * a, -N.y);
}

float3 Omni_TangentToWorld(float3 v, float3 N)
{
    float3 T, B;
    Omni_BuildONB(N, T, B);
    return v.x * T + v.y * B + v.z * N;
}

float3 Omni_WorldToTangent(float3 v, float3 N)
{
    float3 T, B;
    Omni_BuildONB(N, T, B);
    return float3(dot(v, T), dot(v, B), dot(v, N));
}

// Cosine-weighted hemisphere sampling (Malley's method). PDF = cos(theta) / PI.
float3 Omni_SampleCosineHemisphere(float2 u, out float pdf)
{
    float r = sqrt(saturate(u.x));
    float phi = OMNI_TWO_PI * u.y;
    float x = r * cos(phi);
    float y = r * sin(phi);
    float z = sqrt(max(0.0f, 1.0f - x * x - y * y));
    pdf = z * OMNI_INV_PI;
    return float3(x, y, z);
}

// Heitz (2018) "Sampling the GGX Distribution of Visible Normals"
// Ve must be in tangent space (z >= 0) and normalized. Returns microfacet half-vector H in tangent space.
float3 Omni_SampleGGXVNDF(float3 Ve, float roughness, float2 u)
{
    float alpha = max(0.001f, roughness * roughness);

    // Stretch view vector
    float3 Vh = normalize(float3(alpha * Ve.x, alpha * Ve.y, max(1e-5f, Ve.z)));

    // Orthonormal basis around Vh
    float lensq = Vh.x * Vh.x + Vh.y * Vh.y;
    float3 T1 = lensq > 0.0f ? float3(-Vh.y, Vh.x, 0.0f) * rsqrt(lensq) : float3(1.0f, 0.0f, 0.0f);
    float3 T2 = cross(Vh, T1);

    // Parameterization of projected area
    float r = sqrt(saturate(u.x));
    float phi = OMNI_TWO_PI * u.y;
    float t1 = r * cos(phi);
    float t2 = r * sin(phi);
    float s = 0.5f * (1.0f + Vh.z);
    t2 = (1.0f - s) * sqrt(max(0.0f, 1.0f - t1 * t1)) + s * t2;

    float3 Nh = t1 * T1 + t2 * T2 + sqrt(max(0.0f, 1.0f - t1 * t1 - t2 * t2)) * Vh;

    // Unstretch
    return normalize(float3(alpha * Nh.x, alpha * Nh.y, max(0.0f, Nh.z)));
}

// Soft firefly clamp that preserves hue and avoids flat hard-clipped bright pixels.
float3 Omni_SoftClampRadiance(float3 radiance, float maxLuminance)
{
    float lum = dot(radiance, float3(0.2126f, 0.7152f, 0.0722f));
    if (lum <= maxLuminance || lum <= 1e-6f)
        return radiance;
    float compressed = maxLuminance + (lum - maxLuminance) / (1.0f + (lum - maxLuminance));
    return radiance * (compressed / lum);
}

#endif // OMNIRTX_SAMPLING_HLSLI
