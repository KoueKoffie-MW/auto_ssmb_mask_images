% Ensure all Simulink models are closed
bdclose all 

% Change to folder where this file is located
cd(fileparts(which(mfilename)))

% Add folder with CAD geometry to MATLAB path
addpath([pwd filesep 'Achilles_Body_Geometry'])

% Make a backup copy of file we will replace
copyfile(which('Body_CAD.slx'),[pwd filesep 'Body_CAD_ORIG.slx'])

% Overwrite Simscape Vehicle Template file Body_CAD.slx
% with custom Simulink library file with custom CAD geometry.
% File include subsystem with exact same name as in Body_CAD.slx
copyfile('Body_CAD_Achilles.slx',which('Body_CAD.slx'))

% Open sm_car
open_system('sm_car')

% Load a preset that matches CAD body
sm_car_load_vehicle_data('none','198');

% Set field in data structure to ensure custom car geometry 
% will be shown in the model
Vehicle.Chassis.Body.BodyGeometry.class.Value = 'CAD';

% Trigger update of vehicle subsystems
sm_car_config_vehicle('sm_car');
