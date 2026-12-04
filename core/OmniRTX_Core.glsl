// OmniRTX_Core.glsl
// GLSL 460 / Vulkan portable ray-tracing sampling & BRDF utilities.
// Made by Rishon — free to use with credit.

#ifndef OMNIRTX_CORE_GLSL
#define OMNIRTX_CORE_GLSL

const float OMNI_PI     = 3.14159265359;
const float OMNI_TWO_PI = 6.28318530718;
const float OMNI_INV_PI = 0.31830988618;

uint omniPcgHash(uint v)
{
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

uint omniInitRng(uvec2 pixelCoord, uint frameIndex)
{
    uint seed = pixelCoord.x + pixelCoord.y * 4096u;
    return omniPcgHash(seed ^ omniPcgHash(frameIndex));
}

float omniRandFloat(inout uint state)
{
    state = omniPcgHash(state);
    return float(state & 0x00FFFFFFu) / 16777216.0;
}

vec2 omniRandFloat2(inout uint state)
{
    return vec2(omniRandFloat(state), omniRandFloat(state));
}

void omniBuildONB(vec3 N, out vec3 T, out vec3 B)
{
    if (N.z < -0.9999999)
    {
        T = vec3(0.0, -1.0, 0.0);
        B = vec3(-1.0, 0.0, 0.0);
        return;
    }
    float a = 1.0 / (1.0 + N.z);
    float b = -N.x * N.y * a;
    T = vec3(1.0 - N.x * N.x * a, b, -N.x);
    B = vec3(b, 1.0 - N.y * N.y * a, -N.y);
}

vec3 omniSampleGGXVNDF(vec3 Ve, float roughness, vec2 u)
{
    float alpha = max(0.001, roughness * roughness);
    vec3 Vh = normalize(vec3(alpha * Ve.x, alpha * Ve.y, max(1e-5, Ve.z)));

    float lensq = Vh.x * Vh.x + Vh.y * Vh.y;
    vec3 T1 = lensq > 0.0 ? vec3(-Vh.y, Vh.x, 0.0) * inversesqrt(lensq) : vec3(1.0, 0.0, 0.0);
    vec3 T2 = cross(Vh, T1);

    float r = sqrt(clamp(u.x, 0.0, 1.0));
    float phi = OMNI_TWO_PI * u.y;
    float t1 = r * cos(phi);
    float t2 = r * sin(phi);
    float s = 0.5 * (1.0 + Vh.z);
    t2 = (1.0 - s) * sqrt(max(0.0, 1.0 - t1 * t1)) + s * t2;

    vec3 Nh = t1 * T1 + t2 * T2 + sqrt(max(0.0, 1.0 - t1 * t1 - t2 * t2)) * Vh;
    return normalize(vec3(alpha * Nh.x, alpha * Nh.y, max(0.0, Nh.z)));
}

vec3 omniFresnelSchlick(float cosTheta, vec3 F0)
{
    return F0 + (1.0 - F0) * pow(clamp(1.0 - cosTheta, 0.0, 1.0), 5.0);
}

vec3 omniToneMapACES(vec3 x)
{
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

#endif // OMNIRTX_CORE_GLSL
