extends RefCounted
## Five career goals from *specific wins* already in the v1 ledger. No new save
## fields or copied rewards; missing partner/mode evidence stays missing.

static func metrics(ids: Array, wins: Dictionary, modes: Dictionary) -> Dictionary:
	var mirror := 0
	var edges := {}
	var disjoint := {0:0}
	var relay := 0
	for a: int in range(ids.size()):
		var left := str(ids[a])
		if int(wins.get(left+"+"+left,0)) > 0: mirror = 1
		for b: int in range(a+1,ids.size()):
			var right := str(ids[b])
			var key := left+"+"+right if left < right else right+"+"+left
			if int(wins.get(key,0)) <= 0: continue
			var pair := (1 << a) | (1 << b)
			edges[pair] = true
			# Store all attainable disjoint groups, not a greedy first pairing:
			# a later A+C can be necessary even when A+B was recorded first.
			for used: int in disjoint.keys():
				if (used & pair) == 0:
					var count := int(disjoint[used])+1
					disjoint[used|pair] = count
					relay = maxi(relay,count)
	var triangle := 0
	for a: int in range(ids.size()):
		for b: int in range(a+1,ids.size()):
			for c: int in range(b+1,ids.size()):
				var ab := int(edges.has((1 << a)|(1 << b)))
				var ac := int(edges.has((1 << a)|(1 << c)))
				var bc := int(edges.has((1 << b)|(1 << c)))
				triangle = maxi(triangle,ab+ac+bc)
	var fronts := int(int(modes.endless.best_wave)>=15)
	var nightmare := 0
	for mode: String in ["quick","classic"]:
		if int(modes[mode].wins) > 0:
			fronts += 1
			if int(modes[mode].top_win_difficulty) == 4: nightmare += 1
	return {"same_hero_duet":mirror, "triangle_duets":triangle, "disjoint_duets":relay, "three_fronts":fronts, "nightmare_formats":nightmare}
