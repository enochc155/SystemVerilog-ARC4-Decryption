# SystemVerilog-ARC4-Decryption
ARC4 Decryption Circuit using SystemVerilog on FPGA, complete with initializaiton, key-scheduling, and pseudo-random generation algorithms. Also includes cracking module and dual-core parallelization "doublecrack". 

Items used: SystemVerilog, Quartus Prime 25.1, Siemens Questa FPGA, Terasic DE10-Lite Development Board

Init, ksa, prga, and arc4 model the ARC4 cipher when a key is known. Once the ciphertext is loaded, declaring the correct key with switches on the board yields the plaintext, viewable in Quartus' In-System Memory Content Editor. 

Crack and doublecrack model ARC4 when the key is not known. When ciphertext is loaded, crack willl brute-force each key until a match is found (when every character becomes ASCII-readable), or until it runs out of keys. Doublecrack uses two crack modules in parallel to achieve roughly 2x speedup. 

Testbenches are included, with self-checking features that print errors and match expected text output to sim results in Questa. 

# Notes: 

Task3, Task4, and Task5 bring the modules under a single central command module controlling ready/enable protocol and writing outputs to board I/O. Task1 and Task2 were essentially wrappers of init and ksa respectively without bringing other modules in, thus they are not included. Task3 includes the functional bits of Task1 and Task2 along with the prga and arc4 modules. 



