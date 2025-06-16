% --- Example Script to Drive 3dAssetPlotJan_enhanced ---
clear; clc; close all;

% --- 1. Setup Parameters ---
% Add paths if your functions are not in the current directory
% addpath('path_to_your_functions');

% Load Track and Terrain Data (as in your example)
try
    load('Data\Kyalami_Terrain.mat'); % Contains Terrain.local.x_b, .y_b, .Grid_surface
    load('Data\Kyalami_Track.mat');   % Contains Track.local.x_i, .y_i, .z_i, .x_o, ... .x_opt
catch ME
    disp('Error loading Kyalami data. Using simple dummy data instead.');
    disp(ME.message);
    % Create some very simple dummy data if loading fails
    Track.local.x_i.Data = linspace(0,100,101)'; Track.local.y_i.Data = 5*ones(101,1); Track.local.z_i.Data = zeros(101,1);
    Track.local.x_o.Data = linspace(0,100,101)'; Track.local.y_o.Data = -5*ones(101,1);Track.local.z_o.Data = zeros(101,1);
    Track.local.x_opt.Data = linspace(0,100,200)'; Track.local.y_opt.Data = zeros(200,1); Track.local.z_opt.Data = sin(linspace(0,2*pi,200))'*0.5; % Optimal path
    Terrain.local.x_b.Data = linspace(-20,120,50); Terrain.local.y_b.Data = linspace(-20,20,30);
    [X,Y] = meshgrid(Terrain.local.x_b.Data, Terrain.local.y_b.Data);
    Terrain.local.Grid_surface.Data = zeros(size(X)); % Flat terrain
end

road_width = 10; 
curb_len_short = 1; 
tx = Terrain.local.x_b.Data;
ty = Terrain.local.y_b.Data;
tz = Terrain.local.Grid_surface.Data'; % Note: Transpose often needed for surf

% --- 2. Create Road and Terrain ---
fprintf('\n--- Creating Road Surface and Terrain ---\n');
left_boundary = [Track.local.x_i.Data(:), Track.local.y_i.Data(:), Track.local.z_i.Data(:)];
right_boundary = [Track.local.x_o.Data(:), Track.local.y_o.Data(:), Track.local.z_o.Data(:)];

% Call your createRoadSurfacePatch function
% Ensure it's on your MATLAB path
[hRoadPatch, roadStruct, figH, axH] = createRoadSurfacePatch(left_boundary, right_boundary, ...
                                           'CurbSectionLength', curb_len_short, ...
                                           'TerrainX', tx, 'TerrainY', ty, 'TerrainZ', tz);
title(axH, 'Vehicle Animation on Kyalami');
% Adjust initial view if needed, though animateVehicle will take over if following
view(axH, -75, 30); 
drawnow;

% --- 3. Define Vehicle Geometry (vehGeom) ---
% This should match the structure expected by vdynXYplotJan_enhanced
% (based on your original vdynXYplotJan and animateVehicle structures)
% You would load this from your 'Data\Body_h157.png.mat' or define it.
% For this example, let's create a very simple dummy vehGeom.
vehicleMatFile = 'Data\Body_h157.png.mat'; % Path to your MAT file
vehGeom = struct();
try
    loadedData = load(vehicleMatFile); % This should contain allVertices, allFaces etc.
    % Map to the structure vdynXYplotJan_enhanced might expect based on original vdynXYplotJan
    % Original vdynXYplotJan might have vehGeom.Vehicle.vertices, vehGeom.Wheel.vertices
    % If Body_h157.png.mat has 'allVertices', 'allFaces' for the whole vehicle:
    if isfield(loadedData, 'allVertices') && isfield(loadedData, 'allFaces')
        % Crude split: assume first N parts are body, next 4 are wheels if not structured
        % This is a placeholder - you need to ensure vehGeom is structured correctly
        % For simplicity, let's assume 'allVertices' refers to the main body parts
        vehGeom.Vehicle.vertices = loadedData.allVertices;
        vehGeom.Vehicle.faces    = loadedData.allFaces;
        if isfield(loadedData, 'allColors'), vehGeom.Vehicle.colors = loadedData.allColors; end
        if isfield(loadedData, 'allOpacities'), vehGeom.Vehicle.opacities = loadedData.allOpacities; end
    else
        error('MAT file does not contain expected allVertices/allFaces.');
    end
catch ME_load_veh
    disp(['Could not load vehicle MAT file: ' vehicleMatFile '. Using dummy vehicle.']);
    disp(ME_load_veh.message);
    % Dummy vehicle: a simple box for body
    [v, f] = boxFV(2,1,0.5); % length, width, height
    vehGeom.Vehicle.vertices = {v + [0 0 0.25]}; % Center the box slightly above ground
    vehGeom.Vehicle.faces    = {f};
    vehGeom.Vehicle.colors   = {[0.8 0.2 0.2]}; % Red
    vehGeom.Vehicle.opacities= {1.0};
end

% Dummy Wheel Geometry (cylinder)
[v_wheel, f_wheel] = cylinderFV(0.35, 0.2, 20); % radius, width, segments
vehGeom.Wheel.vertices = {v_wheel}; % Single part per wheel for this example
vehGeom.Wheel.faces    = {f_wheel};
vehGeom.Wheel.colors   = {[0.1 0.1 0.1]}; % Dark grey
vehGeom.Wheel.opacities= {1.0};
vehGeom.Wheel.radius   = 0.35;


% --- 4. Simulation Loop Parameters ---
% Use the optimal path from Kyalami_Track.mat as the source for CG data
routeX = Track.local.x_opt.Data;
routeY = Track.local.y_opt.Data;
routeZ = Track.local.z_opt.Data;
numRoutePoints = length(routeX);

if numRoutePoints < 2
    error('Route has too few points for animation.');
end

frameDelaySim = 0.01; % Simulation time step for fetching data
animationFrameDelay = 0.01; % Pause in animation

% --- 5. Vehicle and Camera Settings ---
vehicleYawOffset = -90; % Degrees (vehicle's "left" points along path tangent)

cameraSettings = struct();
cameraSettings.follow = true;
cameraSettings.distance = 15; % Distance behind vehicle
cameraSettings.height = 5;   % Height above vehicle CG
cameraSettings.lookAhead = 10; % How far along path tangent camera looks
cameraSettings.fov = 45;     % Field of View in degrees

% --- 6. Animation Loop ---
fprintf('\n--- Starting Animation Loop ---\n');

% Vehicle parameters (example values)
w_veh = 1.6; % track width
a_veh = 1.2; % CG to front axle
b_veh = 1.4; % CG to rear axle

% Initial vehicle state (can be dynamic in a real simulation)
currentRoll = 0;
currentPitch = 0;

for i = 1:numRoutePoints
    % --- Get Current Vehicle State (Simulated) ---
    % For this example, we take directly from the pre-defined route
    InertCGDisp = [routeX(i), routeY(i), routeZ(i)];
    
    % Calculate Yaw from path tangent
    if i < numRoutePoints
        dx = routeX(i+1) - routeX(i);
        dy = routeY(i+1) - routeY(i);
    else % Last point, use previous segment
        dx = routeX(i) - routeX(i-1);
        dy = routeY(i) - routeY(i-1);
    end
    currentYaw = atan2(dy, dx); % Yaw based on path direction
    
    InertCGAng = [currentRoll, currentPitch, currentYaw]; % [Roll, Pitch, Yaw]
    
    % Simulate some velocity (e.g., based on distance moved)
    if i > 1
        dist_moved = norm(InertCGDisp - [routeX(i-1), routeY(i-1), routeZ(i-1)]);
        sim_speed = dist_moved / frameDelaySim;
    else
        sim_speed = 10; % m/s initial
    end
    InertCGVel = [sim_speed * cos(currentYaw), sim_speed * sin(currentYaw), 0]; % Simplified Vx, Vy
    
    % Simulate steering angles (e.g., proportional to path curvature - very simplified)
    if i > 1 && i < numRoutePoints
        vec1 = [routeX(i)-routeX(i-1), routeY(i)-routeY(i-1)];
        vec2 = [routeX(i+1)-routeX(i), routeY(i+1)-routeY(i)];
        angle_change = atan2(vec1(1)*vec2(2)-vec1(2)*vec2(1), vec1(1)*vec2(1)+vec1(2)*vec2(2)); % Angle between segments
        steer_factor = -0.5 * angle_change; % Proportional steer
    else
        steer_factor = 0;
    end
    delta_sim = [steer_factor, steer_factor, 0, 0]; % FL, FR, RL, RR (simple front steer)
    
    % Simulate tire forces (dummy values)
    tireF_sim = [100, 100, 50, 50; 10, 10, 5, 5]; % [Fx; Fy]
    extTireF_sim = true;
    tireFNorm_sim = 500; % Normalization
    
    % Simulate vehicle stats (dummy values)
    vehStats_sim = [2500, 3]; % RPM, Gear
    extStats_sim = true;
    
    velNorm_sim = 30; % m/s for full length arrow

    % --- Call the Enhanced Animation Function ---
    vdynXYplotJan_enhanced(axH, vehGeom, InertCGDisp, InertCGAng, InertCGVel, delta_sim, ...
                           w_veh, a_veh, b_veh, ...
                           tireF_sim, extTireF_sim, tireFNorm_sim, ...
                           [], false, ... % No reference path in this example loop
                           vehStats_sim, extStats_sim, ...
                           velNorm_sim, ...
                           vehicleYawOffset, cameraSettings, animationFrameDelay);
    
    % Check if figure was closed by user
    if ~ishandle(figH)
        disp('Figure closed by user. Stopping animation.');
        break;
    end
end

fprintf('--- Animation Loop Finished ---\n');

% --- Helper function to create a simple box (vertices and faces) ---
function [V,F] = boxFV(L,W,H)
    x = L/2; y = W/2; z = H/2;
    V = [-x -y -z; x -y -z; x y -z; -x y -z; ...
         -x -y  z; x -y  z; x y  z; -x y  z];
    F = [1 2 3 4; 5 6 7 8; 1 2 6 5; 2 3 7 6; 3 4 8 7; 4 1 5 8];
end

% --- Helper function to create a simple cylinder (vertices and faces) ---
function [V,F] = cylinderFV(r, h, n)
    % Creates vertices and faces for a cylinder aligned with Z-axis
    % r: radius, h: height, n: number of segments around circumference
    
    % Top and bottom circle vertices
    theta = linspace(0, 2*pi, n+1)'; theta(end) = []; % n points
    x_circle = r * cos(theta);
    y_circle = r * sin(theta);
    
    V_bottom = [x_circle, y_circle, zeros(n,1) - h/2];
    V_top    = [x_circle, y_circle, ones(n,1) * h/2];
    V_center_bottom = [0 0 -h/2];
    V_center_top    = [0 0  h/2];
    
    V = [V_bottom; V_top; V_center_bottom; V_center_top];
    
    % Faces
    F_bottom_cap = zeros(n,3);
    F_top_cap    = zeros(n,3);
    F_sides      = zeros(n,4);
    
    idx_center_bottom = 2*n + 1;
    idx_center_top    = 2*n + 2;
    
    for i = 1:n
        next_i = mod(i,n)+1;
        % Bottom cap faces (pointing downwards, so order matters for normal)
        F_bottom_cap(i,:) = [i, next_i, idx_center_bottom];
        % Top cap faces
        F_top_cap(i,:)    = [n+i, idx_center_top, n+next_i]; % Adjusted order for outward normal
        % Side faces
        F_sides(i,:)      = [i, next_i, n+next_i, n+i];
    end
    F = [F_bottom_cap; F_top_cap; F_sides];
end
