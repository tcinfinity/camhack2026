extends RefCounted
## Base class for tests. Use check()/check_eq()/check_near(); a test fails if any check fails.

var tree: SceneTree
var failures: Array[String] = []


func check(cond: bool, msg := "check failed") -> void:
	if not cond:
		failures.append(msg)


func check_eq(got: Variant, want: Variant, msg := "") -> void:
	if got != want:
		failures.append("%s: got %s, want %s" % [msg, got, want])


func check_near(got: float, want: float, eps := 0.001, msg := "") -> void:
	if absf(got - want) > eps:
		failures.append("%s: got %f, want %f (eps %f)" % [msg, got, want, eps])
