# QR Code Generator • https://github.com/masvetak/godot_lib_qr_code_generator
# dd824105de6045a4f8ecf624ac17c46cdc281010 • Godot runtime preload adaptation
# MIT License
#
# Copyright (c) 2023 Marko Švetak
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.

extends RefCounted

var coefficients: Array = []

# ------------------------------------------------------------------------------
# Build-in methods
# ------------------------------------------------------------------------------

func _init(degree: int) -> void:
	if degree < 1 || degree > 255:
		push_error("Degree out of range")

	for _i in range(0, degree - 1):
		coefficients.append(0)
	coefficients.append(1)

	var root: int = 1

	for _i in range(0, degree):
		for j in range(0, coefficients.size()):
			coefficients[j] = self._multiply(coefficients[j], root)
			if j + 1 < coefficients.size():
				coefficients[j] ^= coefficients[j + 1]

		root = self._multiply(root, 0x02)

# ------------------------------------------------------------------------------
# Public methods
# ------------------------------------------------------------------------------

func get_remainder(data: Array) -> Array:
	var result: Array = []
	for _i in coefficients.size():
		result.append(0)

	for byte in data:
		var factor = byte ^ result.pop_front()
		result.append(0);

		for index in coefficients.size():
			result[index] ^= self._multiply(coefficients[index], factor)

	return result;

# ------------------------------------------------------------------------------
# Private methods
# ------------------------------------------------------------------------------

func _multiply(x: int, y: int) -> int:
	if ((x >> 8) != 0 || (y >> 8) != 0):
		push_error("Byte out of range")

	var z: int = 0

	for i in range(7, -1, -1):
		z = ((z << 1)) ^ ((z >> 7) * 0x11D)
		z ^= ((y >> i) & 1) * x

	if (z >> 8) != 0:
		push_error("Assertion error")

	return z
