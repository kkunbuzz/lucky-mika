extends SceneTree
## 主题只构建一次：14 个界面共用同一份 Theme，避免重复创建样式资源。

const JournalType = preload("res://scripts/ui/journal_theme.gd")
const PaperType = preload("res://scripts/ui/paper_theme.gd")

var checks := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var journal_a: Theme = JournalType.build_theme()
	var journal_b: Theme = JournalType.build_theme()
	_check(is_same(journal_a, journal_b), "手账主题返回同一实例")
	_check(journal_a.default_font != null, "手账主题带默认字体")
	_check(journal_a.has_stylebox("panel", "PanelContainer"), "手账面板样式存在")

	var paper_a: Theme = PaperType.build_theme()
	var paper_b: Theme = PaperType.build_theme()
	_check(is_same(paper_a, paper_b), "纸片主题返回同一实例")
	_check(paper_a.has_stylebox("normal", "Button"), "纸片按钮样式存在")

	print("THEME CACHE TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	push_error("FAIL: " + label)
