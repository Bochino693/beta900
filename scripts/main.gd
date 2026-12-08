extends Node
## Cena raiz (main.tscn). Só entrega o controle para o autoload Game,
## que monta todas as telas por código.


func _ready() -> void:
	Game.registrar_host(self)
