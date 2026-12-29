## Names given to AI pilots and to players without a name, all based on famous mathematicians
class_name PilotNames
extends RefCounted

const MATHEMATICIANS: Array[String] = [
	"Abel", "Agnesi", "Archimedes", "Banach", "Bernoulli", "Boole", "Cantor",
	"Cauchy", "Conway", "Descartes", "Diophantus", "Dirichlet", "Eratosthenes",
	"Erdos", "Euclid", "Euler", "Fermat", "Fibonacci", "Fourier", "Galois",
	"Gauss", "Germain", "Gödel", "Hamilton", "Hilbert", "Hypatia", "Jacobi",
	"Johnson", "Khayyam", "Kovalevskaya", "Lagrange", "Laplace", "Leibniz",
	"Lovelace", "Mandelbrot", "Mirzakhani", "Möbius", "Napier", "Newton",
	"Noether", "Pascal", "Poincaré", "Pythagoras", "Ramanujan", "Riemann",
	"Tao", "Thales", "Turing", "Weierstrass", "Zeno",
]

## returns the given amount of random names, without repeating any of them
## or using the ones in the taken list
static func pick(amount: int, taken: Array[String] = []) -> Array[String]:
	var taken_lower: = taken.map(func(n: String): return n.to_lower())
	var names: Array[String] = MATHEMATICIANS.filter(
		func(n: String): return not n.to_lower() in taken_lower)
	names.shuffle()
	return names.slice(0, amount)
