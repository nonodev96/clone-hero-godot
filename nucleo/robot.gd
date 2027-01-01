class_name Robot
extends RefCounted
## Toca solo. Sirve para la demostración y para probar que una partitura se puede tocar.

var motor: Motor
var _siguiente := 0


func _init(el_motor: Motor) -> void:
	motor = el_motor


func avanzar(tiempo: float) -> void:
	var notas := motor.pista.notas
	while _siguiente < notas.size() and notas[_siguiente].tiempo <= tiempo:
		_tocar(notas[_siguiente])
		_siguiente += 1
	# Suelta los dedos cuando no mantienen ninguna nota.
	if _siguiente > 0 and tiempo > notas[_siguiente - 1].tiempo + 0.07:
		for t in 5:
			if motor.trastes >> t & 1 and not _mantiene(t):
				motor.soltar(t, tiempo)
	if motor.star_power >= 0.75:
		motor.activar_star_power()


func _mantiene(traste: int) -> bool:
	for larga in motor.largas:
		if larga.traste == traste:
			return true
	return false


func _tocar(nota: Partitura.Nota) -> void:
	var tiempo := nota.tiempo
	motor.avanzar(tiempo)  # cierra las largas que ya han acabado
	for t in 5:
		var hace_falta := nota.trastes >> t & 1 == 1
		if motor.trastes >> t & 1 and (motor.sin_rasgueo and hace_falta or not hace_falta and not _mantiene(t)):
			motor.soltar(t, tiempo)
	for t in 5:
		if nota.trastes >> t & 1 and motor.trastes >> t & 1 == 0:
			motor.pulsar(t, tiempo)
	if motor.sin_rasgueo and nota.trastes == Partitura.AL_AIRE:
		motor.pulsar(0, tiempo)
	elif not motor.sin_rasgueo and motor.estados[_siguiente] == Motor.Estado.PENDIENTE:
		motor.rasguear(tiempo)
