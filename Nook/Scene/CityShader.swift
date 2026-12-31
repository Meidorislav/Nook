/// The pane is rendered entirely in its own coordinates. Refraction can
/// displace city samples but can never sample a desk or the room's walls.
enum CityShader {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Sky {
        float4 light;    // day, gold, night, dusk
        float4 view;     // crop origin x, time, pan, tilt
        float4 weather;  // rain, snow, haze, cloud
        float4 event;    // event, phase, flash, wind
        float4 solar;    // noon, deep night, solar direction, reserved
    };

    float random(float2 cell) {
        float3 v = fract(cell.xyx * float3(0.1031, 0.1030, 0.0973));
        v += dot(v, v.yzx + 33.33);
        return fract((v.x + v.y) * v.z);
    }

    float disc(float2 p, float radius, float feather = 1.0) {
        return 1.0 - smoothstep(radius - feather, radius + feather, length(p));
    }

    float line(float2 p, float2 a, float2 b, float width) {
        float2 ab = b - a;
        return disc(p - a - ab * saturate(dot(p-a, ab) / dot(ab, ab)), width, 0.85);
    }

    float4 layer(texture2d_array<float> atlas, uint i, float2 p, float3 weights, float blur = 0.0) {
        constexpr sampler s(coord::normalized, filter::linear, mip_filter::linear, address::clamp_to_edge);
        float2 uv = p / float2(1200, 360);
        // A uniform branch skips the unused day, sunset or night slices.
        // Keep the original mip bias, UVs and blend order at transitions.
        float4 color = 0;
        if (weights.x != 0) color += atlas.sample(s, uv, i, level(blur)) * weights.x;
        if (weights.y != 0) color += atlas.sample(s, uv, i+1, level(blur)) * weights.y;
        if (weights.z != 0) color += atlas.sample(s, uv, i+2, level(blur)) * weights.z;
        return color;
    }

    float3 over(float3 back, float4 front) {
        return back * (1.0 - front.a) + front.rgb;
    }

    float3 horizon(float2 p, constant Sky &s) {
        float t = s.view.y;
        float3 w = s.light.xyz;
        float h = saturate((p.y - 10.0) / 253.0);
        float3 top = float3(0.08,0.15,0.59)*w.x + float3(0.14,0.10,0.53)*w.y + float3(0,0.01,0.17)*w.z;
        float3 middle = float3(0.17,0.41,1)*w.x + float3(0.87,0.21,0.40)*w.y + float3(0.03,0.06,0.31)*w.z;
        float3 low = float3(0.79,0.95,1)*w.x + float3(1,0.49,0.09)*w.y + float3(0.16,0.24,0.67)*w.z;
        float3 c = mix(top, middle, min(1.0,h*2.7));
        c = mix(c, low, saturate((h - 0.36)*1.8));

        // Stars and a small crescent on the side opposite the tower.
        if (w.z > 0) {
            float2 cell = floor(p / 21.0);
            float seed = random(cell);
            float2 star = fract(p / 21.0) - 0.15 - fract(seed*float2(23.7,85.3))*0.7;
            c += w.z * step(0.6,seed) * disc(star * 21, 0.7) * (0.56 + 0.28*sin(seed*121+t*0.9));
            float2 moon = p - float2(337, 105 - 28*s.solar.y);
            c += w.z * (0.22*exp(-dot(moon,moon)*0.0007) +
                         disc(moon,19) * (1.0 - disc(moon - float2(7,-5),18))) * float3(0.69,0.86,1);
        }
        // The gold anchor is a warmer orange at dusk and pink at dawn.
        c += s.solar.x * float3(0.06,0.12,0.15);
        if (w.z < 1) {
            float sunX = 791 + s.solar.z*168 - (1.0-s.light.w)*w.y*42;
            float2 sun = p - float2(sunX,197 - w.x*(60 + 56*s.solar.x) + w.z*33);
            float d = dot(sun,sun);
            float3 halo = w.y*float3(1,0.49,0.035) + w.x*float3(0.43,0.32,0.14);
            c += (0.68*exp(-d*0.00008) + 0.58*exp(-d*0.00042)) * halo;
            float3 core = mix(float3(1,1,0.32),float3(1,1,0.87),w.x);
            c = mix(c, core, (1.0-w.z) * disc(sun,28 - 10*w.x,2.1));
            c += (1.0-s.light.w) * w.y * float3(0.02,-0.06,0.22);
        }
        // Independent, slowly drifting banks of angular cumulus.
        float cover = s.weather.w;
        for (int band = 0; band < 2; ++band) {
            float u = p.x - t * (2.8 + s.event.w * 8.0) * (1 + 0.37 * band);
            float x = u / 205.0;
            float a = random(float2(floor(x), band+1));
            float2 q = float2(fract(x)*205 - 102.5, p.y - (76 + 67*a + 44*band));
            q /= (0.62 + 0.46*a + 0.35*cover);
            float shape = max(disc(q*float2(0.11,1),7,1.9),disc((q+float2(3,14))*float2(0.74,1),20,1.9));
            shape = max(shape, disc(q+float2(28,8),14,1.9));
            shape = max(shape, disc(q+float2(-25,7),16,1.9));
            shape *= 1.0 - smoothstep(4.0,7.0,q.y);
            float3 color = w.x * float3(1,0.98,0.92) + w.y * float3(1,0.43,0.14) + w.z*float3(0.10,0.13,0.34);
            color *= 1.0 - 0.16 * smoothstep(-8.0,2.0,q.y);
            float weight = band == 0 ? 1.0 - s.solar.x*0.41 : cover;
            c = mix(c, color, shape * weight * (1.0 - 0.74*w.z));
        }
        return saturate(c);
    }

    float3 skyEvent(float3 c, float2 p, constant Sky &s) {
        int kind = int(s.event.x);
        float f = s.event.y;
        float2 a = p - float2(mix(-95.0,545.0,f), 68.0 - f*27.0);
        float3 dark = float3(0.08,0.10,0.25);
        if (kind == 1) {
            float body = line(a, float2(-10,0), float2(8,0),1.5);
            body += line(a, float2(-3,0),float2(-9,-7),1);
            body += line(a, float2(-1,0),float2(-8,8),1);
            body += line(a, float2(-11,0),float2(-14,-4),1.1);
            c = mix(c, mix(dark,float3(0.77,0.80,1),s.light.z), saturate(body));
            c += float3(1,0.1,0.05) * disc(a-float2(-10,0),2) * step(0.6,cos(s.view.y*6));
            c += 0.23 * line(a, float2(-17,0), float2(-87,3),0.7) * saturate(1.2+a.x/80);
        } else if (kind == 2) {
            float2 q = p - float2(mix(410.0,118.0,f), mix(5.0,107.0,f));
            float tail = line(q, float2(0), float2(99,-35),1.2) * saturate(1.0-q.x*0.01);
            c += sin(f*M_PI_F) * (tail + disc(q,2.5) + 0.55*exp(-dot(q,q)*0.022)) * float3(0.79,0.92,1);
        } else if (kind == 3) {
            for (int i=0; i<3; ++i) {
                float2 q = a + float2(19*i, 12*sin(float(i)*2.1));
                q.x = abs(q.x);
                float rise = sin(s.view.y*9.5+float(i))*4;
                c = mix(c, dark, line(q,float2(0,0),float2(6,rise),0.95));
            }
        } else if (kind == 4) {
            float2 q = p - float2(167,72);
            float theta = atan2(q.y,q.x);
            float r = length(q);
            float spread = 62*(1.0-pow(1.0-f,3.0));
            float spark = pow(max(0.0, cos(theta*19)),5.0);
            float ring = exp(-0.02*pow(abs(r-spread),2.0));
            c += float3(1,0.48,0.24) * (spark*ring*1.9+0.21*exp(-r*r/2100))*sin(M_PI_F*f);
        }
        return c;
    }

    // Sparse traffic below the roofline. The occasional train uses the
    // same track and vanishes behind the foreground poles.
    float3 traffic(float3 c, float2 p, constant Sky &s) {
        if (p.y < 248 || p.y > 301) return c;
        float rail = p.y - 268;
        float3 bridge = mix(float3(0.21,0.28,0.47),float3(0.07,0.09,0.19),s.light.z);
        c = mix(c, bridge, 0.84 * (1.0 - smoothstep(1.0,2.4,abs(rail))));
        c = mix(c, bridge, 0.79 * (1.0 - smoothstep(3.2,4.2,abs(rail-8.5))));
        for (int i=0; i<2; ++i) {
            float u = p.x - (i == 0 ? 23 : -31) * s.view.y;
            float2 q = float2((fract(u / (119-33*i)) - 0.5)*(119-33*i), rail - 4.0 - 5.0*i);
            q.x *= i == 0 ? 1.0 : -1.0;
            c = mix(c,bridge*0.75,disc((q+float2(5,1))*float2(0.48,1),3));
            float3 lamp = i == 0 ? float3(1,0.81,0.5) : float3(1,0.11,0.18);
            c += lamp * (exp(-dot(q,q)/5) + exp(-dot(q,q)/48)*0.19) * (0.57+s.light.z);
        }
        if (s.event.x == 5) {
            float u = p.x - s.view.x - mix(-275.0,530.0,s.event.y);
            if (u>0 && u<262 && rail > -16 && rail < -2) {
                float3 paint = abs(rail+5)<1.6 ? float3(0.97,0.32,0.16) : float3(0.61,0.67,0.76);
                if (abs(rail+11.0)<3 && fract(u/13)>0.32) paint = float3(1,0.85,0.42);
                c = fract(u / 66)<0.035 ? float3(0.11,0.09,0.26) : paint;
            }
        }
        return c;
    }

    // A sliding bead collects a smaller bead in its lane. The refractive
    // normals combine where their rounded profiles overlap.
    float4 beads(float2 p, float t, float intensity, float scale) {
        p /= scale;
        float column = floor(p.x/24);
        float seed = random(float2(column,scale));
        float speed = (4 + 22*seed) * intensity;
        float slide = p.y - t*speed + 5.0*sin(t + column*13);
        float2 cell = float2(column, floor(slide/63));
        float b = random(cell);
        float path = 12.0 + 5.5*sin(p.y*0.062 + seed*36) + 1.6*sin(p.y*0.22+seed*3);
        float2 q = float2(p.x-column*24 - path, fract(slide/63)*63-42);
        float radius = 1.3 + b*1.5;
        float phase = fract(t*0.33+seed);
        float merged = smoothstep(0.65,0.95,phase) + 1.0-smoothstep(0.0,0.42,phase);
        radius += merged*0.32;
        float2 v = q / float2(radius, radius*1.27);
        float2 u = (q-float2(2.6*(1.0-phase),11.0*(1.0-phase))) / 1.38;
        float big = disc(v,1,0.33);
        float small = disc(u,1,0.46)*smoothstep(0.0,0.25,phase)*(1.0-smoothstep(0.7,1.0,phase));
        float2 normal = v*big + u*small;
        float rim = max(big,small);
        float trail = saturate(1.0 - abs(q.x)/1.18) * saturate(1.0+q.y/(11.0 + b*29)) * step(q.y,0.0);
        float glint = saturate(-normal.y - normal.x*0.30) + trail*0.24 - rim*0.08;
        return float4(normal, glint, rim);
    }

    float particles(float2 p, float t, float wind, float size, bool snow) {
        float2 extent = float2(21,34)*size;
        p.y -= t * (snow ? 31 : 173) * size;
        p.x -= wind * (p.y + t * (snow ? 53 : 233) * size) * 0.33;
        if (snow) p.x += sin(t*1.5 + p.y*0.09) * 3;
        float2 cell = floor(p / extent);
        float seed = random(cell);
        float2 q = (fract(p/extent) - (0.26+0.48*fract(seed*float2(19,87)))) * extent;
        if (snow) return disc(q,(0.6 + 1.5*seed)*size,0.82);
        return saturate(1-abs(q.x)/(0.52+size*0.58)) * saturate(1-abs(q.y)/(4+seed*8));
    }

    kernel void city(texture2d_array<float> atlas [[texture(0)]],
                     texture2d<float, access::write> pane [[texture(1)]],
                     constant Sky &s [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
        float2 p = float2(id) + 0.5;
        float time = s.view.y;
        float4 weather = s.weather;
        float3 weights = s.light.xyz;
        float2 glass = p + float2(s.view.x,0);
        float4 bead = 0;
        if (weather.x > 0) {
            bead = beads(glass,time,weather.x,1.0);
            bead += beads(glass,time,weather.x,0.58) * weather.x;
            p += bead.xy * 5.5;
        }
        float2 base = p + float2(s.view.x,47);
        float2 far = base + s.view.zw*34;
        float2 town = base + s.view.zw*69;
        float2 near = base + s.view.zw*116;
        float3 sky = horizon(far,s);
        if (s.event.x > 0 && s.event.x < 5) sky = skyEvent(sky,p+s.view.zw*21,s);
        float3 haze = mix(float3(0.76,0.82,0.89),float3(0.15,0.23,0.52),weights.z);
        sky = mix(sky, haze, weather.w * 0.65);
        float blur = max(0.0,1.66*weather.x - 0.74*bead.w);
        float3 c = over(sky,layer(atlas,0,far,weights,blur));
        c = mix(c,haze,weather.z*0.95);
        float4 fronts = layer(atlas,3,town,weights,blur);
        if (weather.y > 0 && fronts.a > 0.33) {
            float above = layer(atlas,3,town - float2(0,4),weights).a;
            fronts.rgb = mix(fronts.rgb,float3(0.8,0.91,1)*fronts.a,saturate(fronts.a-above));
        }
        if (weights.z > 0 || weights.y > 0) {
            float phase = random(floor(town/float2(13,15))) * 57;
            float pulse = 0.54 * smoothstep(0.85,0.98,sin(time*0.53+phase));
            pulse += 0.49 * s.solar.y * step(0.52,fract(phase));
            fronts.rgb *= 1.0 - pulse * smoothstep(0.48,0.81,fronts.r) * (weights.z+weights.y);
        }
        c = over(c,fronts);
        c = traffic(c,town,s);
        c = mix(c,haze,weather.z*0.43);
        c += s.event.z * float3(0.57,0.62,0.89);
        c = over(c,layer(atlas,6,near,weights));
        if (weather.x > 0 || weather.y > 0) {
            float fall = time * (weather.y > 0 ? 1.0 : 0.5 + 0.7*weather.x);
            float flakes = particles(glass,fall,s.event.w,0.8,weather.y>0);
            flakes += particles(glass,fall,s.event.w,1.5,weather.y>0);
            if (weather.x > 0.8) flakes += particles(glass,fall,s.event.w,1.1,false);
            c += weather.y * flakes * float3(0.95,0.99,1);
            c += (0.44*weather.x*flakes + bead.z) * float3(0.58,0.77,1);
        }
        c = saturate(c);
        // The source colors are display RGB. Metal writes this pane as sRGB.
        float exposure = 0.75 - 0.18 * s.solar.y + 0.06 * s.solar.x;
        pane.write(float4(pow(c,float3(2.17))*exposure,1),id);
    }
    """
}
