class_name SpringDynamicsV2
extends RefCounted

# Second-Order Dynamics spring solver (t3ssel8r analytical formulation)
# Provides snappy, tactile squash-and-stretch / drag tilt / bounce without overshoot explosions.
# f = natural frequency (Hz), z = damping ratio (<1 bouncy, 1 critical), r = initial response (>1 anticipates/snaps)

var _k1: float = 0.0
var _k2: float = 0.0
var _k3: float = 0.0

var value: float = 0.0
var velocity: float = 0.0
var _xp: float = 0.0

var value_v2: Vector2 = Vector2.ZERO
var velocity_v2: Vector2 = Vector2.ZERO
var _xp_v2: Vector2 = Vector2.ZERO


func _init(f: float = 4.2, z: float = 0.58, r: float = 1.15, initial: float = 0.0, initial_v2: Vector2 = Vector2.ZERO) -> void:
	configure(f, z, r)
	reset(initial)
	reset_v2(initial_v2)


func configure(f: float, z: float, r: float) -> void:
	var safe_f: float = maxf(0.1, f)
	var safe_z: float = maxf(0.05, z)
	_k1 = safe_z / (PI * safe_f)
	_k2 = 1.0 / ((TAU * safe_f) * (TAU * safe_f))
	_k3 = r * safe_z / (TAU * safe_f)


func reset(initial: float) -> void:
	value = initial
	_xp = initial
	velocity = 0.0


func reset_v2(initial: Vector2) -> void:
	value_v2 = initial
	_xp_v2 = initial
	velocity_v2 = Vector2.ZERO


func impulse(delta_vel: float) -> void:
	velocity += delta_vel


func impulse_v2(delta_vel: Vector2) -> void:
	velocity_v2 += delta_vel


func step(dt: float, target: float) -> float:
	var h: float = clampf(dt, 0.0001, 0.05)
	var xd: float = (target - _xp) / h
	_xp = target
	var k2_stable: float = maxf(_k2, maxf(h * h * 0.5 + h * _k1 * 0.5, h * _k1))
	value += h * velocity
	velocity += h * (target + _k3 * xd - value - _k1 * velocity) / k2_stable
	return value


func step_v2(dt: float, target: Vector2) -> Vector2:
	var h: float = clampf(dt, 0.0001, 0.05)
	var xd: Vector2 = (target - _xp_v2) / h
	_xp_v2 = target
	var k2_stable: float = maxf(_k2, maxf(h * h * 0.5 + h * _k1 * 0.5, h * _k1))
	value_v2 += h * velocity_v2
	velocity_v2 += h * (target + _k3 * xd - value_v2 - _k1 * velocity_v2) / k2_stable
	return value_v2


func is_settled(target: float, pos_eps: float = 0.002, vel_eps: float = 0.01) -> bool:
	return absf(value - target) <= pos_eps and absf(velocity) <= vel_eps


func is_settled_v2(target: Vector2, pos_eps: float = 0.004, vel_eps: float = 0.02) -> bool:
	return value_v2.distance_to(target) <= pos_eps and velocity_v2.length() <= vel_eps
