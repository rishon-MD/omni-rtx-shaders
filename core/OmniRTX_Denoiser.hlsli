// OmniRTX_Denoiser.hlsli
// Edge-stopping SVGF-style A-Trous wavelet spatial denoiser + temporal reprojection blend.
// Made by Rishon — free to use with credit.

#ifndef OMNIRTX_DENOISER_HLSLI
#define OMNIRTX_DENOISER_HLSLI

float Omni_Luminance(float3 c)
{
    return dot(c, float3(0.2126f, 0.7152f, 0.0722f));
}

// Computes edge-stopping weight between center pixel and neighbor tap.
float Omni_EdgeStoppingWeight(
    float  centerDepth,
    float  tapDepth,
    float3 centerNormal,
    float3 tapNormal,
    float  centerLum,
    float  tapLum,
    float  sigmaDepth,
    float  sigmaNormal,
    float  sigmaLum)
{
    float wDepth = exp(-abs(centerDepth - tapDepth) / max(1e-4f, sigmaDepth * max(centerDepth, 0.1f)));
    float nDot = saturate(dot(centerNormal, tapNormal));
    float wNormal = pow(nDot, sigmaNormal);
    float wLum = exp(-abs(centerLum - tapLum) / max(1e-4f, sigmaLum));
    return wDepth * wNormal * wLum;
}

// Performs one 3x3 A-Trous wavelet pass at stepSize (1, 2, 4, 8...).
float4 Omni_ATrousFilter(
    Texture2D<float4> colorVarianceTex,
    Texture2D<float>  depthTex,
    Texture2D<float4> normalTex,
    SamplerState      pointClamp,
    float2            uv,
    float2            texelSize,
    int               stepSize,
    float             phiColor)
{
    static const float kernel[3] = { 0.25f, 0.5f, 0.25f };

    float4 center = colorVarianceTex.SampleLevel(pointClamp, uv, 0);
    float  cDepth = depthTex.SampleLevel(pointClamp, uv, 0);
    float3 cNorm  = normalize(normalTex.SampleLevel(pointClamp, uv, 0).xyz * 2.0f - 1.0f);
    float  cLum   = Omni_Luminance(center.rgb);
    float  varEst = max(1e-4f, center.a);
    float  sigmaLum = phiColor * sqrt(varEst);

    float3 sumColor = center.rgb;
    float  sumVar   = center.a;
    float  sumW     = 1.0f;

    [unroll]
    for (int y = -1; y <= 1; ++y)
    {
        [unroll]
        for (int x = -1; x <= 1; ++x)
        {
            if (x == 0 && y == 0)
                continue;

            float2 sampleUV = uv + float2(x, y) * (float)stepSize * texelSize;
            if (any(sampleUV < 0.0f) || any(sampleUV > 1.0f))
                continue;

            float4 tap      = colorVarianceTex.SampleLevel(pointClamp, sampleUV, 0);
            float  tapDepth = depthTex.SampleLevel(pointClamp, sampleUV, 0);
            float3 tapNorm  = normalize(normalTex.SampleLevel(pointClamp, sampleUV, 0).xyz * 2.0f - 1.0f);
            float  tapLum   = Omni_Luminance(tap.rgb);

            float kW = kernel[x + 1] * kernel[y + 1];
            float edgeW = Omni_EdgeStoppingWeight(
                cDepth, tapDepth,
                cNorm,  tapNorm,
                cLum,   tapLum,
                0.05f, 64.0f, sigmaLum);

            float w = kW * edgeW;
            sumColor += tap.rgb * w;
            sumVar   += tap.a * (w * w);
            sumW     += w;
        }
    }

    return float4(sumColor / sumW, sumVar / (sumW * sumW));
}

#endif // OMNIRTX_DENOISER_HLSLI
