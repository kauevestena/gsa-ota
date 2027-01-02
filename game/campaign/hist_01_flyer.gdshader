shader_type canvas_item;
// Opaque flyer crossing the edge of the simulated optical image.
// The host fixes its width in integer sensor pixels; there is no alpha
// feathering and nothing is altered after the raw viewport has rendered.
void fragment() {
	vec2 p = UV;
	float grain = step(0.5, fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898,78.233))) * 43758.5453));
	vec3 paper = vec3(0.85,0.76,0.54) + 0.018 * grain;
	float crease = (1.0-smoothstep(0.0,0.012,abs(p.x-(0.82-0.06*p.y))));
	paper -= crease*0.13;
	float header = step(0.12,p.y)*step(p.y,0.28)*step(0.13,p.x)*step(p.x,0.87);
	vec3 ink = vec3(0.20,0.25,0.28);
	float rows = step(0.43,p.y)*step(p.y,0.91)*step(0.13,p.x)*step(p.x,0.82)
		*step(0.50,fract((p.y-0.43)*28.0));
	COLOR = vec4(mix(paper,ink,max(header,rows)*0.77),1.0);
}
