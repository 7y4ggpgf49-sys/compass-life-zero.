#include <metal_stdlib>
using namespace metal;

// Schwarzschild orbit in impact-parameter units, u = b / r. The photon
// travels in the plane spanned by the line of sight and the pixel. Integrate
// u'' + u = (3M/b)u² to its crossings of the inclined accretion disk.
static float2 compassOrbit(float2 ray, float curvature, float angle) {
    const float step = angle / 12.0f;
    for (int j = 0; j < 12; ++j) {
        ray.y += 0.5f * step * ray.x * (curvature * ray.x - 1.0f);
        ray.x = clamp(ray.x + step * ray.y, -1.0f, 2.0f);
        ray.y += 0.5f * step * ray.x * (curvature * ray.x - 1.0f);
    }
    return ray;
}

static float compassNoise(float2 cell) {
    float3 p = fract(cell.xyx * float3(.1031f, .11369f, .13787f));
    p += dot(p,p.yzx + 19.19f);
    return fract((p.x+p.y)*p.z);
}

static float compassCloud(float2 uv) {
    float2 f = fract(uv), i = floor(uv);
    f = f * f * (3.0f - 2.0f*f);
    float a = mix(compassNoise(i),compassNoise(i+float2(1,0)),f.x);
    float b = mix(compassNoise(i+float2(0,1)),compassNoise(i+float2(1,1)),f.x);
    return mix(a,b,f.y);
}

static float compassDisk(float r, float2 azimuth, float t, float power, float footprint) {
    // Circular differential rotation. Use a direction vector so noise is
    // continuous across the angular seam. Attenuate fine bands at small sizes.
    float invR = 0.46f/max(r,0.38f);
    float phase = 2.4f*t * invR * sqrt(invR) - 5.0f*r;
    float2 flow = float2(cos(phase),sin(phase));
    float2 dir = float2(dot(azimuth,flow),dot(azimuth,float2(-flow.y,flow.x)));
    // Shear neighbouring strata at different speeds. Advected noise warps
    // the narrower filaments without a seam at the angular wrap.
    float eddy = compassCloud(dir*2.6f + float2(4.8f*r-.14f*t,9.2f*r));
    float knot = compassCloud(dir*8.3f + float2(eddy*3.4f,17.f*r-.23f*t));
    float smoke = .52f*eddy + .48f*knot;
    float strands = sin(98.0f*r + 7.3f*smoke + dir.x*2.0f);
    float wave = 0.31f + 1.15f*smoke + 0.34f*strands*saturate(1.2f-footprint*28.0f);
    float edge = smoothstep(.40f-footprint,.45f+footprint,r)*(1.0f-smoothstep(.71f,.93f+footprint,r));
    // Follow a luminous knot through the same bent rays as the disk.
    // Its trailing filament shears at the local orbital velocity.
    float knotAngle = 2.9f*t + 3.6f*r + .35f*sin(1.3f*t);
    float trace = dot(azimuth,float2(cos(knotAngle),sin(knotAngle)));
    wave += 1.4f*smoothstep(.73f,1.f,trace)*smoothstep(.41f,.58f,r);
    float beaming = (1.05f - 0.48f*azimuth.x*sqrt(invR));
    return wave * edge * beaming * invR * invR * (1.12f+power*0.75f);
}

[[ stitchable ]] half4 compassSingularity(float2 position, half4 color, float4 rect,
                                          float t, float energy, float roll, float pitch,
                                          float ember, float pulse, float quality, float diskGain) {
    float scale = max(1.0f, min(rect.z,rect.w));
    float2 p = ((position-rect.xy)*2.0f - rect.zw) / scale;
    float2 axis = float2(cos(roll),sin(roll));
    p = float2(dot(p,axis),dot(p,float2(-axis.y,axis.x))) / pulse;
    float b = max(length(p),0.0001f);
    float wave = sin(29.f*b-3.4f*t+2.f*p.y);
    float wiggle = .038f*wave*energy + .063f*sin(t*.58f+b*9.f);
    p += float2(-p.y,p.x)*wiggle*(1.f-smoothstep(.5f,1.f,b));
    if (b >= 1.0f) return half4(0);
    const float shadow = .356f;
    const float mass = shadow / 5.19615242f;
    float pixel = clamp(0.72f/scale,0.003f,0.024f);
    if (b < shadow - .012f) return half4(0,0,0,color.a);
    float2 radial = p / b;
    float inc = sin(pitch), view = cos(pitch);
    float crossing = atan2(inc,radial.y*view);
    float2 azimuth = normalize(float2(radial.x*sin(crossing),cos(crossing)/view));
    float bend = 3.0f*mass/b;
    float2 first = compassOrbit(float2(0,1),bend,crossing);
    float r = b/max(.005f,first.x);
    float emission = 0.0f;
    if (r < 1.0f) emission = compassDisk(r,azimuth,t,energy,pixel);
    // The far side appears again in a narrower, inverted secondary arc.
    if (quality > 0.5f && b < .56f && b > shadow-.015f) {
        float2 second = compassOrbit(first,bend,3.14159265f);
        float back = b/max(.005f,second.x);
        if (back < 1.0f && first.x > 0.0f) {
            emission += .72f*compassDisk(back,-azimuth,t-.28f,energy,pixel*2.0f);
        }
    }
    float d = b-shadow;
    float twist = dot(radial,float2(cos(t),sin(t)));
    float light = .92f-.23f*radial.x+.13f*twist;
    float rimWidth = max(.009f,pixel*.92f);
    float ring = exp2(-abs(d)/rimWidth);
    float halo = exp2(-abs(d)*16.0f);
    float equator = exp2(-abs(p.y - .012f*sin(p.x*7.0f+t))*15.0f);
    float envelope = 1.0f-smoothstep(.53f,1.0f,b);
    float fog = (.09f + .38f*equator)*envelope;
    float glow = (2.8f*ring+.37f*halo)*light + fog;
    float flicker = 1.f+.13f*sin(1.07f*t+.58f*sin(.47f*t))+.065f*wave;
    float streak = pow(saturate(dot(radial,float2(cos(2.7f*t),sin(2.7f*t)))),12.f);
    emission += streak * (1.9f*ring+.53f*halo);
    float intensity = (emission*diskGain*flicker + glow*(.63f+.52f*energy+.31f*diskGain)) * smoothstep(shadow-.012f,shadow+.002f,b);
    intensity *= 1.0f-smoothstep(.86f,1.0f,b);
    // HDR-like shoulder: amber haze, molten gold and near-white hot filaments.
    float3 response = mix(float3(2.55f,1.20f,.32f),float3(2.75f,.65f,.12f),ember);
    float3 rgb = 1.0f-exp2(-response*intensity);
    rgb.b += .36f*smoothstep(1.45f,3.25f,intensity);
    float alpha = max(1.0f-smoothstep(shadow+.02f,shadow+.17f,b),max(rgb.r,max(rgb.g,rgb.b)));
    return half4(half3(saturate(rgb)),half(saturate(alpha))) * color.a;
}

// Inverse sampling draws edge features toward the mass. The compact support
// and zero slope at its boundary remove the need for a persistent texture.
[[ stitchable ]] float2 fridayLens(float2 position, float2 center, float radius,
                                   float strength, float motion, float phase) {
    float2 offset = position-center;
    float d2 = dot(offset,offset);
    if (d2 >= radius*radius || d2 < .0001f || strength <= 0.f) return position;
    float d = sqrt(d2);
    float u = d/radius;
    float falloff = 1.f-smoothstep(.08f,1.f,u);
    float ripple = (.15f+.19f*motion)*sin(19.f*u-phase);
    float shift = strength*falloff*min(d*1.18f,32.f)*(1.f+.24f*ripple);
    float twist = strength*falloff*falloff*(.83f+.12f*sin(phase*.5f+u*6.f));
    float2 axis = float2(cos(twist),sin(twist));
    float2 bent = offset*axis.x+float2(-offset.y,offset.x)*axis.y;
    float2 delta = bent*(1.f+shift/d)-offset;
    return position + delta * min(1.f,54.f/max(length(delta),.001f));
}

// Solve the inverse trajectory in a warped polar grid. Each angular lane
// has its own clock and repeated births. Radius decreases as time^(2/3)
// toward impact, so the same temporal tail stretches as it falls.
[[ stitchable ]] half4 fridayInfall(float2 position, half4 color, float4 box, float t,
                                     float horizon, float density, float energy) {
    float2 p = position-box.xy-box.zw*.5f;
    float d = length(p);
    float span = box.z*.5f-horizon;
    float r = (d-horizon)/span;
    if (r <= 0.f || r >= 1.f || density <= 0.f) return half4(0);
    float lanes = floor(12.f+27.f*density);
    float churn = .018f*sin(11.f*r-t*1.1f) + .009f*sin(26.f*r+.7f*t);
    float turn = atan2(p.y,p.x)*0.15915494f + .24f*log(.065f+r) + churn;
    float slot = fract(turn)*lanes;
    float lane = floor(slot);
    float seed = compassNoise(float2(lane,8.9f));
    float speed = .22f+.14f*seed+.06f*energy;
    float birth = t*speed + compassNoise(float2(lane,4.3f));
    float jitter = compassNoise(float2(lane,floor(birth)));
    float side = abs(fract(slot)-(.28f+.44f*jitter))*6.2831853f*d/lanes;
    float delay = r*sqrt(r) - (1.f-fract(birth));
    float width = mix(.24f,.72f,r)*(.75f+seed*.5f);
    float point = exp2(-abs(delay)*220.f);
    float stream = delay > 0.f ? exp2(-delay*(19.f+95.f*r)) : 0.f;
    float light = (point+.62f*stream)*exp2(-side*side/(width*width));
    float alpha = saturate(light*(.42f+.54f*seed+.2f*energy)) * smoothstep(0.f,.05f,r)
                * (1.f-smoothstep(.75f,1.f,r))*smoothstep(0.f,.09f,fract(birth));
    return half4(1.h,.71h,.26h,1.h)*half(alpha)*color.a;
}

#include <SwiftUI/SwiftUI_Metal.h>

// Inverse-map each fragment back to the real SwiftUI bubble. The same path
// in reverse builds the next message without storing a snapshot of its text.
[[ stitchable ]] half4 fridayAbsorb(float2 position, SwiftUI::Layer layer, float2 hole,
                                    float2 size, float pad, float horizon, float progress,
                                    float gravity, float count) {
    float t = saturate(progress);
    float2 v = position - hole;
    float d = length(v);
    if (t >= .9999f || d <= horizon) return half4(0);
    float g = saturate(gravity);
    // Stagger neighboring word and glyph lanes before the common final plunge.
    float lane = atan2(v.y,v.x);
    float shear = sin(11.f*lane) + .38f*sin(47.f*lane + d*.04f);
    t = saturate(t + .22f*g*t*(1.f-t)*shear);
    float travel = pow(t,1.45f + .6f*g);
    float scale = pow(max(.0001f,1.f-travel),.71f);
    float2 axis = normalize(float2(pad)+size*.5f-hole);
    float2 crossAxis = float2(-axis.y,axis.x);
    float radius = max(1.f,length(size));
    // Nearer glyphs stretch first. A tighter late spiral draws the dust
    // all the way around the shadow as its radial speed increases.
    float pull = 1.f-smoothstep(horizon,radius*.67f,d);
    float angle = g*(.48f*t*t*pull + 4.8f*pow(t,14.f)) + .055f*g*t*sin(.09f*d-8.f*t);
    float2 ray = v*cos(angle) + float2(-v.y,v.x)*sin(angle);
    float2 q = float2(dot(ray,axis),dot(ray,crossAxis))/scale;
    q.x *= 1.f + .34f*g*t*pull;
    q.y *= 1.f + g*(.65f*t*pull + 2.9f*travel);
    float2 src = hole + axis*q.x + crossAxis*q.y;
    float2 local = src - pad;
    if (any(local < 0.f) || any(local >= size)) return half4(0);
    half4 ink = layer.sample(src);
    if (count < 1.f) return ink;
    // A stable, jittered grid in source space assigns one fragment to
    // each cell. No per-particle CPU objects or full-screen buffers.
    float pitch = sqrt(max(1.f,size.x*size.y/count));
    float2 cell = floor(local/pitch);
    float seed = compassNoise(cell);
    float2 jitter = float2(seed,compassNoise(cell+17.f))*.34f-.17f;
    float2 center = (cell+.5f+jitter)*pitch;
    half4 pigment = layer.sample(center+pad);
    float2 delta = (local-center)/pitch;
    float2 radial = normalize(src-hole);
    float along = dot(delta,radial);
    float across = dot(delta,float2(-radial.y,radial.x));
    float2 streak = float2(along/(1.f+3.4f*t*g),across);
    float dotAlpha = 1.f-smoothstep(.07f,.21f+.10f*seed,length(streak));
    float luminance = dot(float3(pigment.rgb),float3(.3f,.6f,.1f));
    float dissolve = smoothstep(.49f+seed*.19f,.74f+seed*.19f,t);
    float glow = (.58f + .39f*seed + luminance)*dotAlpha*float(pigment.a);
    half alpha = half(saturate(glow));
    half4 gold = half4(half3(1.f,.51f+.38f*seed,.09f+.46f*luminance)*alpha,alpha);
    return mix(ink,gold,half(dissolve));
}

// Warp the shaped text run as one image so ligatures, emoji and RTL survive.
// Keep the baseline tangent to an arc about the projected horizon.
[[ stitchable ]] float2 fridayArc(float2 position, float2 size, float2 hole, float energy) {
    float x = (position.x - clamp(hole.x, size.x*.25f, size.x*.75f))/max(1.f,size.x*.75f);
    float side = hole.y > size.y*.5f ? 1.f : -1.f;
    float sag = (22.f + 2.f*saturate(energy)) * (x*x - .45f);
    return position - float2(0.f,side*sag);
}
