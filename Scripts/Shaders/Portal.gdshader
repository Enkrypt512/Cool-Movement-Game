// ============================================================================
//  Portal
// ----------------------------------------------------------------------------
// One portal mouth: the oval disc draws the shape,the rim glows in its own end's colour and the view through the doorway is painted from the far side's render.
//
// The rim is measured against the disc's real radius,so it follows the mouth whatever size or oval shape the pair was built with.
// ============================================================================

shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// The far side's view,painted into the mouth so the doorway shows where it leads.
uniform sampler2D Portal_View : filter_linear_mipmap;
uniform vec4 Rim_Colour : source_color = vec4(0.16,0.45,1.0,1.0);
// How thick the glowing rim is,as a fraction of the mouth disc's radius.
uniform float Rim_Width : hint_range(0.0,0.5) = 0.06;
// The radius the disc was built with before the mouth's own size stretched it into an oval,so the rim is measured against the real edge whatever size the mouth is.
uniform float Mouth_Radius : hint_range(0.05,4.0) = 0.5;

// The mouth's own coordinates,so the rim follows the disc rather than whatever layout the mesh happens to use.
varying vec3 Mouth_Position;

void vertex() {
	Mouth_Position = VERTEX;
}

void fragment() {
	// How far out the fragment sits on the disc:0 in the middle,1 exactly on the lip;the disc's thin side lands on 1 too,so the edge glows the same colour as the rim.
	float Radius = length(Mouth_Position.xz) / Mouth_Radius;
	// The rim fades in over the outermost slice of the oval,which is what gives the edge its glow.
	float Rim_Mix = smoothstep(1.0 - Rim_Width,1.0,Radius);
	// The far side is sampled at this fragment's own screen position:the viewport camera carries the viewer's own view through the pair,so the picture already lines up with the world and hands over with no jump when you walk through.
	vec3 View_Colour = texture(Portal_View,SCREEN_UV).rgb;
	ALBEDO = mix(View_Colour,Rim_Colour.rgb,Rim_Mix);
	EMISSION = Rim_Colour.rgb * Rim_Mix * 0.6;
	ALPHA = 1.0;
}
