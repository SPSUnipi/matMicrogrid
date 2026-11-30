Description of the folders:
- functions_simulations: it contains the files to simulate the algorithms in references [1-4], thus the code to simulate the load following, the rolling horizon and the cycle charging operation of an isolated mini-grid
- OptimizationFunctions: it contains the main code to execute the optimization of a mini-grid considering three operating strategies: the load following, the rolling horizon and the cycle charging, as in [1-4]
- RunSimulations: the code enables to simulate the operation of a mini-grid whose design is fixed a priori.
- RollingOptimizer: it contains the code to execute the core of the rolling horizon algorithm, which is the optimization of the operation of the system based on Mixed-Integer Linear Programming, as detailed in [2-4]. The algorithm is a particle swarm optimization, which iteratively draws different possible designs of the system and evaluates the net present cost of the system for each of them. The latter is done using the simulations in the folder "functions_simulations".
- CalculateIrradiancePhotovoltaic: calculates the production of a photovoltaic plant based on the Graham model and the HDKR model (See [1]). The files in the folder are used in the initialization phases
- LoadData: it contains demand data used in the algorithm. The data are used in the initialization phase.
- Auxilary: auxilary files used by the algorithm. The files can be used in the initialization phase.
- AverageTemp: auxilary scripts used by the algorithm to evaluate the dynamic of the ambient temperature
- Other: it contains other optional functions (can be missing)

Note: the files related to the cycle charging operation can be missing
Note: MATLAB packages econometrics, optimization and parallel
Note: to fully run the package including the rolling-horizon mode, CPLEX solver is required [free for students], accessible from: https://www.ibm.com/it-it/products/ilog-cplex-optimization-studio
      Once installed, please add the path "$(installation folder IBM CPLEX; typically Programs)\IBM\ILOG\CPLEX_Studio1263\cplex\matlab" and subfolders to the Path of matlab.
      The above can be done through the "Set Path" botton in the Matlab main page; administration rights may be required to save the settings.

References: 

[1] D. Fioriti, R. Giglioli, D. Poli, G. Lutzemberger, A. Vanni, P. Salza, Optimal sizing of a mini-grid in developing countries, taking into account the operation of an electrochemical storage and a fuel tank, International Conference on CleanElectrical Power (ICCEP) (2017). 
[2] D. Fioriti, R. Giglioli, D. Poli, G. Lutzemberger, A. Vanni, P. Salza, Optimal sizing of a hybrid mini-grid considering the fuel procurement and a rolling horizon system operation, EEEIC (2017).
[3] D. Fioriti, R. Giglioli, D. Poli, G. Lutzemberger, A. Micangeli, R. Del Citto, I. Perez-Arriaga, and P. Duenas-Martinez, Stochastic sizing of isolated rural mini-grids, including effects of fuel procurement and operational strategies, Electric Power Systems Research, vol. 160, pp. 419-428, jul 2018.
[4] D. Fioriti, D. Poli, P. Duenas-Martinez, and A. Micangeli, Multiple design options for sizing off-grid microgrids: A novel single-objective approach to support multi-criteria decision making, Sustainable Energy, Grids and Networks, vol. 30, 100644, june 2022.