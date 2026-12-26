class_name StoryPage
extends Resource

@export var title: String = ""
@export var kicker: String = ""
@export_multiline var mika_body: String = ""
@export_multiline var system_body: String = ""
@export var system_poem: String = ""
@export var system_label: String = "系统报错手帐"
@export var system_style: String = "journal"
@export var image_path: String = ""


func _init(page_title: String = "", page_kicker: String = "",
		page_mika_body: String = "", page_system_body: String = "",
		page_system_poem: String = "", page_system_label: String = "系统报错手帐",
		page_image: String = "", page_system_style: String = "journal") -> void:
	title = page_title
	kicker = page_kicker
	mika_body = page_mika_body
	system_body = page_system_body
	system_poem = page_system_poem
	system_label = page_system_label
	system_style = page_system_style
	image_path = page_image
