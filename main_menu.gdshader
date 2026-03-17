shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;

void fragment() {
    vec2 uv = SCREEN_UV;
    
    // 1. 更微弱的鱼眼边缘变形 (高级感来源于克制)
    uv = uv * 2.0 - 1.0;
    vec2 offset = uv.yx / 8.0; // 分母越大，变形越弱
    uv = uv + uv * offset * offset;
    uv = uv * 0.5 + 0.5;
    
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
        COLOR = vec4(0.0, 0.0, 0.0, 1.0);
    } else {
        // 2. 极其轻微的色差分离 (红蓝重影)
        float r = texture(screen_texture, uv + vec2(0.001, 0.0)).r;
        float g = texture(screen_texture, uv).g;
        float b = texture(screen_texture, uv - vec2(0.001, 0.0)).b;
        
        // 3. 细腻的扫描线 (直接与游戏的 240p 像素网格对齐)
        // 240.0 是我们游戏的高度，这样正好每1个像素有一条扫描线
        float s = sin(uv.y * 240.0 * 3.14159265);
        s = (s * 0.5 + 0.5) * 0.15 + 0.85; // 降低扫描线黑度的对比
        
        // 4. 屏幕边缘暗角 (Vignette)
        float vignette = uv.x * uv.y * (1.0 - uv.x) * (1.0 - uv.y);
        vignette = clamp(pow(16.0 * vignette, 0.25), 0.0, 1.0);
        
        COLOR = vec4(r, g, b, 1.0) * vec4(vec3(s), 1.0) * vec4(vec3(vignette), 1.0);
    }
}