 %% Example Data (Assuming 'Track.local' structure exists)
% --- Define Road Width and Curb Lengths ---
load Data\Kyalami_Terrain.mat
load Data\Kyalami_Track.mat

road_width = 10; % Example width
curb_len_short = 1; % Example short curb length (likely triggers interpolation)
curb_len_long = 10;  % Example long curb length (likely defaults to per-segment)

% --- Define Sample Terrain Data (Replace with your actual terrain data) ---
% Ensure tx and ty cover the range of your track data
tx = Terrain.local.x_b.Data;
ty = Terrain.local.y_b.Data;
tz = Terrain.local.Grid_surface.Data';

% --- 5. Define Vehicle Yaw Offset ---
% Vehicle's "front" (its local X-axis) will be rotated by this amount
% around its local Z-axis before being aligned to the path tangent.
% For example, 90 degrees means the vehicle's original "left side" will point forward along the path.
vehicleYawOffset = -90; % Degrees

% --- 6. Define Camera Settings ---
% The animateVehicle function will handle camera updates if settings.follow is true.
cameraSettings = struct();
cameraSettings.follow = true;      % Enable camera following
cameraSettings.distance = 20;      % Distance behind the vehicle
cameraSettings.height = 3;         % Height above the vehicle's Z position
cameraSettings.lookAhead = 5;      % How far along the tangent the camera should target
cameraSettings.sideOffset = 7.5;
% If you wanted a fixed view instead:
% cameraSettings.follow = false;
% cameraSettings.fixedView = [45, 30]; % Azimuth, Elevation

% --- 7. Call the animateVehicle Function ---

% 5. Using Boundaries + Short Curb Length + Terrain
fprintf('\n--- Example 5: Boundaries + Short Curb + Terrain ---\n');
left_boundary = [ Track.local.x_i.Data(:),  Track.local.y_i.Data(:), Track.local.z_i.Data(:) ];
right_boundary = [ Track.local.x_o.Data(:),  Track.local.y_o.Data(:), Track.local.z_o.Data(:) ];
[patchH5, roadStruct5, figH5, axH5] = createRoadSurfacePatch(left_boundary, right_boundary, 'CurbSectionLength', curb_len_short, 'TerrainX', tx, 'TerrainY', ty, 'TerrainZ', tz);
title(figH5.CurrentAxes, 'Mode 5: Boundaries + Short Curb Length + Terrain'); 

animateVehicle(axH5, 'Data\Body_h157.png.mat', Track.local.x_opt.Data, Track.local.y_opt.Data, Track.local.z_opt.Data, 0.01, vehicleYawOffset, cameraSettings);
% animateVehicle(axH5, 'Data\Body_h157.png.mat', Track.local.x_opt.Data, Track.local.y_opt.Data, Track.local.z_opt.Data, 0.05)