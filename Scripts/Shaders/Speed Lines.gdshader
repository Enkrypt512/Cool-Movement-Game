// ============================================================================
//  Speed Lines
// ----------------------------------------------------------------------------
// The streaks that pull in towards the middle of the screen while the player moves fast: a ring of lines that spins and redraws itself every step.
//
// Which lines exist is decided by a hash of the angle and the time step,so the streaks flicker in and out instead of sliding round as one solid wheel.
// ============================================================================

shader_type canvas_item;

uniform float Line_Count : hint_range(50.0,500.0) = 220.0;
uniform float Line_Density : hint_range(0.1,1.0) = 0.5;
uniform float Line_Sharpness : hint_range(0.01,0.3) = 0.3;
uniform float Inner_Radius : hint_range(0.0,1.0) = 0.4;
uniform float Line_Speed : hint_range(0.0,30.0) = 12.0;
uniform float Rotation_Speed : hint_range(-2.0,2.0) = 2.0;
uniform float Line_Alpha : hint_range(0.0,1.0) = 0.7;
uniform vec4 Line_Color : source_color = vec4(0.0,0.0,0.0,1.0);

// A cheap one dimensional hash,used to decide whether a line exists this step;the same angle and step always give the same answer,so the flicker is steady rather than noise.
float Hash(float Seed) {
	return fract(sin(Seed) * 43758.5453123);
}

void fragment() {
	// The screen is squared up first so the streaks radiate evenly instead of stretching with the window's shape.
	vec2 Screen_Position = (UV - vec2(0.5)) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x,1.0);
	float Distance = length(Screen_Position);
	float Angle = atan(Screen_Position.y,Screen_Position.x) + (TIME * Rotation_Speed);
	float Angle_Index = floor((Angle + 3.14159) / (2.0 * 3.14159) * Line_Count);
	float Time_Step = floor(TIME * Line_Speed);
	// How far the fragment sits from the middle of its slice,which is what turns the angle into a thin line rather than a wedge.
	float Angle_Fraction = fract((Angle + 3.14159) / (2.0 * 3.14159) * Line_Count) - 0.5;
	float Line = smoothstep(Line_Sharpness,0.0,abs(Angle_Fraction));
	// Only a share of the slices are drawn,which is what leaves the gaps between the streaks.
	float Line_Exists = step(1.0 - Line_Density,Hash(Angle_Index * 12.34 + Time_Step));
	// The middle of the screen is left clear so the streaks never cover what the player is looking at.
	float Center_Mask = smoothstep(Inner_Radius,Inner_Radius + 0.2,Distance);
	float Alpha = Line * Line_Exists * Center_Mask * Line_Alpha;
	COLOR = vec4(Line_Color.rgb,Line_Color.a * Alpha);
}
