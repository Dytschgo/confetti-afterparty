shader_type spatial;
render_mode cull_disabled;

// Vertex alpha is a finish code in the opaque geometry. Brass, cast iron,
// opal lamps and distant painted rock can share a single draw per assembly.
uniform bool detailed = true;
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	vec3 dye = OUTPUT_IS_SRGB ? COLOR.rgb : pow(max(COLOR.rgb,vec3(0.0)),vec3(2.2));
	float metal = smoothstep(.29,.44,COLOR.a) * (1.0-step(.69,COLOR.a));
	float vitreous = step(.68,COLOR.a) * (1.0-step(.84,COLOR.a));
	float opal = step(.84,COLOR.a);
	ALBEDO = dye * (1.0-.91*opal);
	ROUGHNESS = .62 - .36*metal - .45*vitreous - .28*opal;
	METALLIC = .055 + .42*metal;
	SPECULAR = .39+.16*metal+.22*vitreous;
	EMISSION = dye*(.075+.105*metal+.42*vitreous+.915*opal);
	if (detailed) {
		vec3 sky = (INV_VIEW_MATRIX * vec4(reflect(-VIEW,NORMAL),0.0)).xyz;
		float bevel = pow(1.0-clamp(abs(dot(NORMAL,VIEW)),0.0,1.0),3.0);
		float strip = 1.0-smoothstep(.012,.105,abs(sky.y-.48+.15*sky.x));
		float amber = 1.0-smoothstep(.016,.084,abs(sky.y+.29-.06*sky.z));
		float fire = sin(5.0*at.y+9.0*at.x+6.0*at.z);
		vec3 shine = vec3(1.,.83,.58)*strip + vec3(.98,.37,.12)*amber*.8;
		EMISSION += dye*opal*.035*fire;
		EMISSION += (metal*.39+vitreous*.74)*(shine*(.28+.72*dye)+bevel*vec3(.28,.33,.46));
		EMISSION += vitreous*bevel*vec3(.49,.66,.79);
	} else {
		EMISSION += dye*(.076*metal+.12*vitreous);
	}
}
