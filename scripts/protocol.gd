extends RefCounted
# Статьи КоАП и суммы (проверены в декабре 2026), правильное решение по водителю.

const ARTICLES := {
	"12.7.1": ["12.7 ч.1 без прав", "5000–15000 ₽"],
	"12.7.2": ["12.7 ч.2 лишён прав", "30000 ₽"],
	"12.8": ["12.8 ч.1 опьянение", "45000 ₽ и лишение 1,5–2 года"],
	"12.9.2": ["12.9 ч.2 скорость +20…40", "750 ₽"],
	"12.9.3": ["12.9 ч.3 скорость +40…60", "1500–2250 ₽"],
	"12.12": ["12.12 ч.1 красный свет", "1500 ₽"],
	"12.25": ["12.25 ч.2 не остановился", "7000–10000 ₽"],
	"12.37": ["12.37 ч.2 нет ОСАГО", "800 ₽"],
}

static func violations(t: Dictionary) -> Array:
	var out: Array = []
	if not t.license:
		out.append("12.7.2" if t.deprived else "12.7.1")
	if t.drunk:
		out.append("12.8")
	if t.top > 100:
		out.append("12.9.3")
	elif t.top > 80:
		out.append("12.9.2")
	if t.ran_red:
		out.append("12.12")
	if t.fled:
		out.append("12.25")
	if not t.osago:
		out.append("12.37")
	return out

static func measure(t: Dictionary) -> String:
	if t.stolen or t.armed:
		return "detain"
	if t.drunk or not t.license:
		return "suspend"
	return "fine" if not violations(t).is_empty() else "release"
