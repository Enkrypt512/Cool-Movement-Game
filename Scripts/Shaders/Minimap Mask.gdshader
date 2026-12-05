// ============================================================================
//  Minimap Mask
// ----------------------------------------------------------------------------
// Cuts the minimap into a disc and draws the ring around it,so the map reads as a radar instead of a square picture.
//
// The disc is measured from the layer's own centre,so the border follows the map whatever size it is drawn at.
// ============================================================================

shader_type canvas_item;

uniform float Radius : hint_range(0.0,1.0) = 0.5;
uniform float Border_Width : hint_range(0.0,0.25) = 0.015;
uniform vec4 Border_Color : source_color = vec4(1.0,1.0,1.0,1.0);

void fragment() {
	float Distance = distance(UV,vec2(0.5,0.5));
	// Anything outside the radius is thrown away,which is what turns the square map texture into a disc.
	float In_Circle = 1.0 - step(Radius,Distance);
	// The border only covers the outermost slice,so it sits on the edge of the disc rather than across it.
	float Ring = smoothstep(Radius - Border_Width,Radius,Distance) * In_Circle;
	COLOR.rgb = mix(COLOR.rgb,Border_Color.rgb,Ring);
	COLOR.a *= In_Circle;
}
