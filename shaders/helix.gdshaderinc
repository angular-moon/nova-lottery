// Both stars follow the same inclined ellipse, half a period apart.
// The stage clock already integrates the changing draw and lock speeds.
const float DISK_TILT = .161;
const float HELIX_E = .15;
const vec2 HELIX_PLANE = vec2(1.,.85);
const float HELIX_PITCH = .36;

float helix_phase(float t) {
    return mod(.78*t,TAU);
}

// One Newton step for Kepler's equation M = E - e sin(E) at low eccentricity.
vec2 helix_direction(float mean) {
    float anomaly = mean + HELIX_E*sin(mean)/(1.-HELIX_E*cos(mean));
    return vec2(cos(anomaly),sin(anomaly));
}

// Counter the growing lens during spin-up, then spiral into the shadow.
float helix_radius(float power, float collapse) {
    return 2.24-.32*power-.92*collapse;
}

// The wake leaves tangent to the orbit, then fans out into the dust.
float helix_drift(float lag) {
    return HELIX_PITCH*(sqrt(.25+lag*lag)-.5);
}

float helix_lag(float drift) {
    return sqrt(drift*(drift+HELIX_PITCH))/HELIX_PITCH;
}
