// omni_rtx_gi.gdshader
// Godot 4 screen-space ray-marched reflection & bounce GI spatial/post shader.
// Attach to a full-screen ColorRect or QuadMesh in a SubViewport / CanvasLayer.
// Made by Rishon — free to use with credit.

shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex  : hint_depth_texture, filter_nearest;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest;

uniform int   ray_steps      : hint_range(4, 32)   = 12;
uniform float gi_intensity   : hint_range(0.0, 3.0) = 0.85;
uniform float max_distance   : hint_range(0.5, 20.0) = 6.0;
uniform float thickness      : hint_range(0.01, 1.0) = 0.18;

vec3 reconstruct_view_pos(vec2 uv, float depth, mat4 inv_proj) {
    vec4 ndc = vec4(uv * 2.0 - 1.0, depth, 1.0);
    vec4 view = inv_proj * ndc;
    return view.xyz / max(1e-5, view.w);
}

void fragment() {
    vec2 uv = SCREEN_UV;
    float depth = texture(depth_tex, uv).r;
    vec3 base_col = texture(screen_tex, uv).rgb;

    if (depth <= 0.0001) {
        ALBEDO = base_col;
        ALPHA = 1.0;
    } else {
        vec4 nr = texture(normal_tex, uv);
        vec3 normal_vs = normalize(nr.xyz * 2.0 - 1.0);
        vec3 pos_vs = reconstruct_view_pos(uv, depth, INV_PROJECTION_MATRIX);
        vec3 view_dir = normalize(-pos_vs);
        vec3 refl_dir = reflect(-view_dir, normal_vs);

        vec3 step_vec = refl_dir * (max_distance / float(ray_steps));
        vec3 curr_pos = pos_vs + normal_vs * 0.04;
        vec3 bounce_col = vec3(0.0);
        float hit = 0.0;

        for (int i = 0; i < ray_steps; i++) {
            curr_pos += step_vec;
            vec4 proj = PROJECTION_MATRIX * vec4(curr_pos, 1.0);
            vec2 sample_uv = (proj.xy / max(1e-5, proj.w)) * 0.5 + 0.5;
            if (any(lessThan(sample_uv, vec2(0.0))) || any(greaterThan(sample_uv, vec2(1.0)))) {
                break;
            }
            float sample_depth = texture(depth_tex, sample_uv).r;
            vec3 sample_vs = reconstruct_view_pos(sample_uv, sample_depth, INV_PROJECTION_MATRIX);
            float diff = sample_vs.z - curr_pos.z;
            if (diff > 0.0 && diff < thickness) {
                bounce_col = texture(screen_tex, sample_uv).rgb;
                hit = 1.0 - float(i) / float(ray_steps);
                break;
            }
        }

        float roughness = nr.a;
        vec3 result = base_col + bounce_col * hit * (1.0 - roughness * 0.7) * gi_intensity;
        ALBEDO = clamp(result, 0.0, 1.0);
        ALPHA = 1.0;
    }
}
