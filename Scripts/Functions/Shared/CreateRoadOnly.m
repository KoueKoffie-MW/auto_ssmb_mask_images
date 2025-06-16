load('Scene_CRGplat.mat')
load('Scene_Skidpad.mat')

[hPatch, road, figHandle, axHandle] = createRoadSurfacePatch(Scene_Skidpad.centerline, Scene_Skidpad.w, 'CurbSectionLength', 1.5);
[hPatch2, road2, figHandle2, axHandle2] = createRoadSurfacePatch(Scene_CRGplat.centerline, Scene_CRGplat.width, 'CurbSectionLength', 1.5);

% Load Track and Terrain Data
    load('Data\Kyalami_Terrain.mat'); % Contains Terrain.local.x_b, .y_b, .Grid_surface
    load('Data\Kyalami_Track.mat');   % Contains Track.local.x_i, .y_i, .z_i, .x_o, ... .x_opt

curb_len_short = 1; 
tx = Terrain.local.x_b.Data;
ty = Terrain.local.y_b.Data;
tz = Terrain.local.Grid_surface.Data'; % Note: Transpose often needed for surf
left_boundary = [Track.local.x_i.Data(:), Track.local.y_i.Data(:), Track.local.z_i.Data(:)];
right_boundary = [Track.local.x_o.Data(:), Track.local.y_o.Data(:), Track.local.z_o.Data(:)];

% Call your createRoadSurfacePatch function
% Ensure it's on your MATLAB path
[hPatch3, road3, figHandle3, axHandle3] = createRoadSurfacePatch(left_boundary, right_boundary, 'CurbSectionLength', curb_len_short, 'TerrainX', tx, 'TerrainY', ty, 'TerrainZ', tz);

