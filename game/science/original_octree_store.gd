extends RefCounted
## Detached original internal-record and resource reference; never a live cloud.
const CHUNK := 65536
const LEAF := 4096
const DEPTH := 16
const BYTES := 48
const RAM_MAX := 268435456
const VISUAL_MAX := 250000

static func _whole(n: Variant) -> bool:
	return (n is int or n is float) and is_finite(float(n)) and n>=0 and n<=1e9 and float(n)==floorf(float(n))
static func chunks(n: Variant) -> Dictionary:
	if not _whole(n):
		return {}
	var sizes: Array = []
	var bytes: Array = []
	var remaining := int(n)
	while remaining > 0:
		var count := mini(remaining,CHUNK)
		sizes.append(count)
		bytes.append(count*BYTES)
		remaining -= count
	return {"sizes":sizes,"bytes":bytes}
static func overflow(n: Variant) -> Dictionary:
	if not _whole(n):
		return {}
	var primary := mini(int(n),LEAF)
	var remaining := int(n)-primary
	var pages: Array = []
	while remaining>0:
		var count := mini(remaining,LEAF)
		pages.append(count)
		remaining-=count
	return {"primary":primary,"overflow_pages":pages}
static func visual_budget(n: Variant) -> int:
	return mini(int(n),VISUAL_MAX) if _whole(n) and n>0 else -1
static func contains(row: Array,lo: Array,hi: Array) -> bool:
	if row.size()<5 or lo.size()!=3 or hi.size()!=3:
		return false
	for i in 3:
		var v: Variant = row[i+2]
		if not (v is int or v is float) or not is_finite(float(v)) or not (lo[i] is int or lo[i] is float) or not (hi[i] is int or hi[i] is float) or not is_finite(float(lo[i])) or not is_finite(float(hi[i])) or v<lo[i] or v>hi[i]:
			return false
	return true
static func serialize(records: Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(records.size()*BYTES)
	for i in records.size():
		var row: Array=records[i]
		var off:=i*BYTES
		out.encode_s64(off,int(row[0]))
		for j in 4:
			out.encode_double(off+8+j*8,float(row[j+1]))
		out.encode_float(off+40,float(row[5]))
		out.encode_u32(off+44,(int(row[6])&0xffff)|((int(row[7])&0xff)<<16)|(int(row[8])<<24))
	return out
static func digest(bytes: PackedByteArray) -> String:
	var hash:=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish().hex_encode()
static func replay(c: Dictionary) -> Array:
	if not _whole(c.get("budget_bytes")) or c.budget_bytes==0 or c.budget_bytes>RAM_MAX or not c.get("chunk_bytes") is Array or not c.get("steps") is Array:
		return []
	var mru: Array = []
	var corrupt := {}
	var results: Array = []
	var resident := 0
	var evictions := 0
	var reloads := 0
	for s: Dictionary in c.steps:
		if not _whole(s.get("chunk")) or s.chunk>=c.chunk_bytes.size():
			return []
		var n:=int(s.chunk)
		var bytes: Variant=c.chunk_bytes[n]
		if not _whole(bytes) or bytes==0 or bytes>c.budget_bytes:
			return []
		var hit:=mru.has(n)
		if s.action=="corrupt_evicted":
			if hit:
				return []
			corrupt[n]=true
		elif s.action=="query_corrupt":
			if hit or not corrupt.has(n):
				return []
		elif s.action=="ingest" or s.action=="query":
			if hit:
				mru.erase(n)
			else:
				if corrupt.has(n):
					return []
				if s.action=="query":
					reloads+=1
				while resident+int(bytes)>c.budget_bytes:
					var old: int=mru.pop_back()
					resident-=int(c.chunk_bytes[old])
					evictions+=1
				resident+=int(bytes)
			mru.push_front(n)
		else:
			return []
		results.append({"mru":mru.duplicate(),"resident_bytes":resident,"evictions":evictions,"reloads":reloads})
	return results

## Detached admission arithmetic: compare the signed-long decimal as text
## before converting the weight, which may exceed a JSON double's exact range.
static func admission(n: Variant, budget: Variant, weight: Variant) -> Variant:
	if not _whole(n) or not _whole(budget) or budget == 0 or budget > RAM_MAX or not weight is String:
		return null
	if weight.is_empty() or weight[0] == "0" or weight.length() > 19:
		return null
	for i in weight.length():
		var digit: int = weight.unicode_at(i)
		if digit < 48 or digit > 57:
			return null
	if weight.length() == 19 and weight > "9223372036854775807":
		return null
	if n == 0:
		return true
	var ceiling := str(int(budget))
	if weight.length() > ceiling.length() or (weight.length() == ceiling.length() and weight > ceiling):
		return false
	return mini(int(n), CHUNK) <= floori(float(budget) / float(weight.to_int()))

## Detached revision witness. Rejection preserves the prior committed IDs
## and derived validity, without allocating scientific records.
static func replay_admission(c: Dictionary) -> Array:
	if not c.get("steps") is Array or admission(0,c.get("budget_bytes"),c.get("weight_bytes_decimal")) != true:
		return []
	var revision := 0
	var committed: Array = []
	var derived := false
	var results: Array = []
	for step: Variant in c.steps:
		if not step is Dictionary or not step.get("sample_ids") is Array:
			return []
		var ids: Array = step.sample_ids
		for id: Variant in ids:
			if not _whole(id):
				return []
		var accepted: bool = admission(ids.size(),c.budget_bytes,c.weight_bytes_decimal)
		if accepted:
			revision += 1
			committed = ids.duplicate()
			derived = true
		results.append({"accepted":accepted,"revision":revision,"committed_ids":committed.duplicate(),"derived_valid":derived})
	return results
