extends RefCounted
## Only the order of translucent battle markings. Opaque characters, props
## and walls still depth-occlude everything here. World UI stays at default.
const TRACES := -8 # footprints, cracks and similar decorative marks
const ZONE_FILL := -7 # persistent fields and the exterior of an enemy ward
const SPELL_RIM := -6 # players' circles and floor ornament
const INTENT_FILL := -4
const PERSISTENT_RIM := -3 # gold protective rim, above translucent floors
const SUPPORT_RIM := -2 # dashed blue-green support orders
const ENTRANCE_RIM := -1 # doors warning of an incoming formation
const DANGER_RIM := 0 # immediate hostile footprint remains on its original layer
