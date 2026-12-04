// OmniRTX_Reservoir.hlsli
// Lightweight ReSTIR-style weighted reservoir resampling for many-light direct & GI passes.
// Made by Rishon — free to use with credit.

#ifndef OMNIRTX_RESERVOIR_HLSLI
#define OMNIRTX_RESERVOIR_HLSLI

struct OmniReservoir
{
    uint   selectedId;     // Light or virtual point light index
    float3 samplePos;      // Hit position or light position
    float3 sampleNormal;   // Hit normal (for GI)
    float3 radiance;       // Unshadowed target radiance
    float  weightSum;      // Running sum of RIS weights
    float  W;              // Final unbiased contribution weight: (1 / p_hat) * (weightSum / M)
    uint   M;              // Number of candidates seen
};

OmniReservoir Omni_EmptyReservoir()
{
    OmniReservoir r;
    r.selectedId   = 0xFFFFFFFFu;
    r.samplePos    = float3(0.0f, 0.0f, 0.0f);
    r.sampleNormal = float3(0.0f, 1.0f, 0.0f);
    r.radiance     = float3(0.0f, 0.0f, 0.0f);
    r.weightSum    = 0.0f;
    r.W            = 0.0f;
    r.M            = 0u;
    return r;
}

bool Omni_UpdateReservoir(
    inout OmniReservoir r,
    uint candidateId,
    float3 pos,
    float3 normal,
    float3 rad,
    float risWeight,
    float rand01)
{
    r.weightSum += max(0.0f, risWeight);
    r.M += 1u;

    if (r.weightSum > 0.0f && rand01 < (risWeight / r.weightSum))
    {
        r.selectedId   = candidateId;
        r.samplePos    = pos;
        r.sampleNormal = normal;
        r.radiance     = rad;
        return true;
    }
    return false;
}

void Omni_FinalizeReservoir(inout OmniReservoir r, float targetPdf)
{
    if (r.M == 0u || targetPdf <= 1e-6f)
    {
        r.W = 0.0f;
        return;
    }
    r.W = r.weightSum / (targetPdf * (float)r.M);
}

// Merge a temporal or spatial neighbor reservoir into dst, clamping neighbor M to avoid stale bias.
bool Omni_MergeReservoirs(
    inout OmniReservoir dst,
    OmniReservoir neighbor,
    float neighborTargetPdf,
    uint maxHistoryM,
    float rand01)
{
    if (neighbor.M == 0u || neighbor.W <= 0.0f)
        return false;

    uint clampedM = min(neighbor.M, maxHistoryM);
    float risWeight = neighborTargetPdf * neighbor.W * (float)clampedM;

    uint prevM = dst.M;
    bool selected = Omni_UpdateReservoir(
        dst,
        neighbor.selectedId,
        neighbor.samplePos,
        neighbor.sampleNormal,
        neighbor.radiance,
        risWeight,
        rand01);
    dst.M = prevM + clampedM;
    return selected;
}

#endif // OMNIRTX_RESERVOIR_HLSLI
