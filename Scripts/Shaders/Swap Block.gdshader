// ============================================================================
//  Swap Block
// ----------------------------------------------------------------------------
// The face of a swap block: the Space Challenge triangle mask tiles across it and slides downward,so the solid colour reads as a moving surface rather than a flat painted box.
//
// While the block is air the same mask leaves only the triangle edges,drawing them as a white dotted outline,so a player can still see where the block will come back.
// ============================================================================

shader_type spatial;
render_mode blend_mix, depth_draw_opaque;

// The triangle mask,credited to Lilly Kyu,from the Space Challenge map for Counter-Strike 2.
uniform sampler2D Triangle_Pattern : filter_linear_mipmap,repeat_enable;
// The block's own colour,set by Swap Block.gd to match the colour it is solid on.
uniform vec4 Block_Color : source_color = vec4(0.85,0.12,0.12,1.0);
// Emission strength while solid;Swap Block.gd fades this to zero when the block turns to air.
uniform float Emission_Energy : hint_range(0.0,4.0) = 0.8;
// 1 while the block is solid and 0 while it is air,which is what swaps the fill for the dotted outline.
uniform float Active : hint_range(0.0,1.0) = 1.0;
// How many masks fit across one unit of the block;higher values give smaller triangles.
uniform float Triangle_Scale : hint_range(0.25,40.0) = 4.0;
// How fast the mask slides down,measured in masks per second.
uniform float Scroll_Speed : hint_range(-4.0,4.0) = 0.5;
// How far the pale triangles lean towards white rather than the block's own colour.
uniform float Paleness : hint_range(0.0,1.0) = 0.82;
// How dark the ground between the pale triangles is compared with the block's own colour.
uniform float Darkness : hint_range(0.0,1.0) = 0.7;
// How visible the dotted outline is while the block is air.
uniform float Outline_Opacity : hint_range(0.0,1.0) = 0.85;
// How brightly the dotted outline glows while the block is air,so it reads in a dark room.
uniform float Outline_Glow : hint_range(0.0,4.0) = 1.1;
// How many dots fit along one unit of the block.
uniform float Dot_Scale : hint_range(1.0,60.0) = 16.0;

// The block's own coordinates,so the mask is measured in the block's space and never in whatever size the mesh was built at.
varying vec3 Block_Position;
// The face direction in the block's own space,so which way the camera looks never changes which face the mask is read from.
varying vec3 Block_Normal;

// Reads the mask on all three faces and blends them by how much the surface points at each,which keeps the seams from showing where two faces meet.
float Sample_Mask(vec3 Face_Weights,vec2 Offset) {
	vec2 Side_Point = Block_Position.zy * Triangle_Scale + Offset;
	vec2 Top_Point = Block_Position.xz * Triangle_Scale + Offset;
	vec2 Front_Point = Block_Position.xy * Triangle_Scale + Offset;
	float Mask = texture(Triangle_Pattern,Side_Point).r * Face_Weights.x;
	Mask += texture(Triangle_Pattern,Top_Point).r * Face_Weights.y;
	Mask += texture(Triangle_Pattern,Front_Point).r * Face_Weights.z;
	return Mask;
}

void vertex() {
	Block_Position = VERTEX;
	Block_Normal = NORMAL;
}

void fragment() {
	vec3 Face_Weights = pow(abs(Block_Normal),vec3(4.0));
	Face_Weights /= max(Face_Weights.x + Face_Weights.y + Face_Weights.z,0.0001);
	// The mask is a grey triangle on white,so this one value splits the pale triangles from the darker ground between them.
	float Mask = Sample_Mask(Face_Weights,vec2(0.0,TIME * Scroll_Speed));
	float Split = 0.875;
	float Pale = smoothstep(Split - 0.03,Split + 0.03,Mask);
	vec3 Pale_Color = mix(Block_Color.rgb,vec3(1.0),Paleness);
	vec3 Dark_Color = Block_Color.rgb * Darkness;
	vec3 Solid_Albedo = mix(Dark_Color,Pale_Color,Pale);
	// The line where the mask crosses the split is the triangle edge,which is the white outline.
	float Edge_Width = max(fwidth(Mask) * 1.5,0.002);
	float Edge = 1.0 - smoothstep(0.0,Edge_Width,abs(Mask - Split));
	// The edge is broken into dots only while the block is air,so the solid block keeps a solid white outline.
	float Dots = step(0.45,fract((Block_Position.x + Block_Position.y + Block_Position.z) * Dot_Scale));
	float Air_Amount = 1.0 - Active;
	float Seam_Pattern = mix(Edge,Edge * Dots,Air_Amount);
	float Seam_Alpha = Seam_Pattern * Outline_Opacity;
	// The block's own colour is transparent,so the triangles and the outline read through it.
	float Body_Alpha = mix(0.55,0.0,Air_Amount);
	ALBEDO = mix(Solid_Albedo,vec3(1.0),Air_Amount);
	EMISSION = Solid_Albedo * Emission_Energy * Active + vec3(1.0) * Seam_Pattern * Outline_Glow;
	ALPHA = max(Body_Alpha,Seam_Alpha);
	ROUGHNESS = 0.55;
	SPECULAR = 0.2;
}
