extends "res://v2.gd"

# A/B teras merdiveni zemin plakasina takiliyordu: yandan cikiliyor
func stairs(a, b, width):
	if a.z == -27:
		var s = signf(a.x)
		a = Vector3(24 * s, 0, -40)
		b = Vector3(30 * s, 3, -40)
	super(a, b, width)
