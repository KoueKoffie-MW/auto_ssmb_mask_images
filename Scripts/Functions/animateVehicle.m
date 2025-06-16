function animateVehicle(axHandle, vehicleMatFilePath, routeX, routeY, routeZ, frameDelay, vehicleYawOffsetDegrees, cameraSettings)
% Animates a multi-part vehicle patch along a specified 3D route.
% Calculates orientation based on route tangent and assumes Z is up.
% Vehicle can have an additional yaw offset. Camera follows the vehicle.
% Vehicle data is expected to be in a .mat file with cell arrays:
% 'allVertices', 'allFaces', and optionally 'allColors', 'allOpacities'.
%
% Args:
%   axHandle (handle): Handle to the axes where the animation should occur.
%   vehicleMatFilePath (string): Full path to the .mat file.
%   routeX (vector): Vector of X coordinates for the vehicle's route.
%   routeY (vector): Vector of Y coordinates for the vehicle's route.
%   routeZ (vector): Vector of Z coordinates for the vehicle's route.
%   frameDelay (double, optional): Pause time between frames (e.g., 0.05). Default: 0.05.
%   vehicleYawOffsetDegrees (double, optional): Additional yaw rotation for the vehicle
%                                                in degrees around its Z-axis. Default: 0.
%   cameraSettings (struct, optional): Structure with camera parameters:
%                                      .follow (boolean, default: true)
%                                      .distance (double, default: 15) - distance behind vehicle
%                                      .height (double, default: 5) - height above vehicle
%                                      .lookAhead (double, default: 3) - how far along tangent to look
%                                      .fixedView (vector, if .follow is false, e.g. [az, el])

% --- Input Validation and Defaults ---
if nargin < 5 || isempty(axHandle) || ~ishandle(axHandle) || ~strcmp(get(axHandle,'Type'), 'axes') || ...
   (~ischar(vehicleMatFilePath) && ~isstring(vehicleMatFilePath)) || ...
   ~isvector(routeX) || ~isvector(routeY) || ~isvector(routeZ) || ...
   length(routeX) ~= length(routeY) || length(routeX) ~= length(routeZ) || length(routeX) < 2
    error('Invalid input arguments. Requires axes handle, vehicle .mat path, and route X, Y, Z vectors (min length 2).');
end
if ~exist(vehicleMatFilePath, 'file')
    error('Vehicle .mat file not found: %s', vehicleMatFilePath);
end
if nargin < 6 || isempty(frameDelay) || ~isnumeric(frameDelay) || frameDelay < 0
    frameDelay = 0.05; % Default pause time
end
if nargin < 7 || isempty(vehicleYawOffsetDegrees) || ~isnumeric(vehicleYawOffsetDegrees)
    vehicleYawOffsetDegrees = 0; % Default no yaw offset
end
if nargin < 8 || isempty(cameraSettings) || ~isstruct(cameraSettings)
    cameraSettings = struct('follow', true, 'distance', 15, 'height', 5, 'lookAhead', 3);
else
    if ~isfield(cameraSettings, 'follow'), cameraSettings.follow = true; end
    if cameraSettings.follow
        if ~isfield(cameraSettings, 'distance'), cameraSettings.distance = 15; end
        if ~isfield(cameraSettings, 'height'), cameraSettings.height = 5; end
        if ~isfield(cameraSettings, 'lookAhead'), cameraSettings.lookAhead = 3; end
    elseif ~isfield(cameraSettings, 'fixedView') % if not following, ensure fixedView is present or default
        cameraSettings.fixedView = [30 30]; % Default az, el if fixedView not provided
    end
end


numRoutePoints = length(routeX);
routePositions = [routeX(:), routeY(:), routeZ(:)]; % Ensure column vectors and combine

% --- Load Vehicle Data ---
try
    fprintf('Loading multi-part vehicle data for animation from: %s\n', vehicleMatFilePath);
    vehicleData = load(vehicleMatFilePath);

    if isfield(vehicleData, 'allVertices') && iscell(vehicleData.allVertices) && ...
       isfield(vehicleData, 'allFaces') && iscell(vehicleData.allFaces)

        numParts = numel(vehicleData.allVertices);
        if numParts == 0 || numel(vehicleData.allFaces) ~= numParts
            error('allVertices and allFaces must be corresponding non-empty cell arrays in %s.', vehicleMatFilePath);
        end
        fprintf('  %d vehicle parts loaded.\n', numParts);

        hasColors = isfield(vehicleData, 'allColors') && iscell(vehicleData.allColors) && numel(vehicleData.allColors) == numParts;
        hasOpacities = isfield(vehicleData, 'allOpacities') && iscell(vehicleData.allOpacities) && numel(vehicleData.allOpacities) == numParts;
        if hasColors
            fprintf('  Color data for parts found.\n');
        else
            fprintf('  No color data (allColors) found; using default color.\n');
        end
        if hasOpacities
            fprintf('  Opacity data (allOpacities) for parts found.\n');
        else
            fprintf('  No opacity data found; using default opacity.\n');
        end
    else
        error('Expected cell arrays "allVertices" and "allFaces" not found in %s, or they are not cell arrays.', vehicleMatFilePath);
    end
catch ME_load
    warning('Failed to load or process vehicle data from %s. Error: %s', vehicleMatFilePath, ME_load.message);
    rethrow(ME_load);
end

% --- Pre-calculate Yaw Offset Rotation Matrix (around Z-axis) ---
yawOffsetRad = deg2rad(vehicleYawOffsetDegrees);
R_yaw_offset = [cos(yawOffsetRad) -sin(yawOffsetRad) 0;
                sin(yawOffsetRad)  cos(yawOffsetRad) 0;
                0                  0                 1];

% --- Calculate Tangents (Direction of Travel) ---
tangents = zeros(numRoutePoints, 3);
forward_diff = diff(routePositions, 1, 1);

if isempty(forward_diff) && numRoutePoints >= 2
    tangents(:,:) = repmat([1 0 0], numRoutePoints, 1);
    warning('Route points are identical; vehicle will not move, orientation is default.');
elseif isempty(forward_diff) && numRoutePoints < 2
     error('Route requires at least 2 points.');
else
    tangents(1,:) = forward_diff(1,:);
    for i = 2:(numRoutePoints - 1)
          vec1 = forward_diff(i,:);
          vec2 = forward_diff(i-1,:);
          norm_vec1 = norm(vec1);
          norm_vec2 = norm(vec2);
          if norm_vec1 < eps && norm_vec2 < eps
              avg_tangent = [1 0 0];
          elseif norm_vec1 < eps
              avg_tangent = vec2 / (norm_vec2 + eps);
          elseif norm_vec2 < eps
              avg_tangent = vec1 / (norm_vec1 + eps);
          else
              avg_tangent = (vec1 / norm_vec1 + vec2 / norm_vec2) / 2;
          end
          tangents(i,:) = avg_tangent;
    end
    tangents(end,:) = forward_diff(end,:);
end

for i = 1:numRoutePoints
    normT = norm(tangents(i,:));
    if normT > eps
        tangents(i,:) = tangents(i,:) / normT;
    else
        if i > 1
            tangents(i,:) = tangents(i-1,:);
        else
            tangents(i,:) = [1 0 0];
        end
    end
end

% --- Initial Plot ---
fprintf('Plotting initial vehicle position...\n');
hVehiclePatches = gobjects(numParts, 1);

current_pos_idx = 1;
P = routePositions(current_pos_idx,:); % Current Position
T_path = tangents(current_pos_idx,:);  % Path Tangent (Local X direction of path)
U_world = [0 0 1];                     % World Up vector (Global Z)

N_path = cross(U_world, T_path);       % Path Normal (Local Y direction of path)
if norm(N_path) < eps % If T_path is parallel to U_world (e.g., vertical path segment)
    % Choose an arbitrary N_path perpendicular to U_world, then re-calculate T_path
    % This case implies T_path is [0 0 1] or [0 0 -1]
    % If T_path is along Z, N_path can be along X or Y. Let's pick Y.
    N_path = cross([0 1 0], T_path); % if T_path is [0 0 +/-1], N_path becomes [+/-1 0 0] or [-/+1 0 0]
    if norm(N_path) < eps % if [0 1 0] was also parallel (should not happen if T_path is Z-aligned)
        N_path = cross([1 0 0], T_path); % backup
    end
end
N_path = N_path / (norm(N_path)+eps);

% Recalculate T_path to ensure it's orthogonal to N_path and U_world (if U_world is the vehicle's "up")
% For vehicle orientation, we usually want its "up" vector to align with U_world if possible.
% The vehicle's local Z should align with U_world.
% The vehicle's local X (after yaw offset) should align with T_path.
Vehicle_Up = U_world;
Vehicle_Forward_temp = T_path; % This is the direction the vehicle's *new* front should point

Vehicle_Left = cross(Vehicle_Up, Vehicle_Forward_temp);
if norm(Vehicle_Left) < eps % Forward and Up are parallel
     % This happens if T_path is along Z-axis. Vehicle is moving straight up/down.
     % We need to define a consistent "Forward" for the vehicle body if its path is vertical.
     % Let's assume if moving vertically, vehicle's "nose" still tries to point along world X if no other info.
     % Or, use the *previous* tangent if available and not vertical.
    if current_pos_idx > 1 && norm(cross(U_world, tangents(current_pos_idx-1,:))) > eps
        Vehicle_Forward_temp = tangents(current_pos_idx-1,:);
        Vehicle_Left = cross(Vehicle_Up, Vehicle_Forward_temp);
    else % Default to world Y as Vehicle_Left if still can't determine
        Vehicle_Left = [0 1 0]; 
    end
end
Vehicle_Left = Vehicle_Left / (norm(Vehicle_Left) + eps);
Vehicle_Forward = cross(Vehicle_Left, Vehicle_Up); % This is the vehicle's actual forward, orthogonal to its Left and Up
Vehicle_Forward = Vehicle_Forward / (norm(Vehicle_Forward) + eps);


% Path Orientation Matrix (transforms from a frame aligned with T_path, N_path, U_world to World)
Rot_path = [Vehicle_Forward', Vehicle_Left', Vehicle_Up']; % Columns are basis vectors in world frame

% Effective rotation: first apply local yaw, then align with path
Rot_effective = Rot_path * R_yaw_offset;

hold(axHandle, 'on');
for j = 1:numParts
    partVertices = vehicleData.allVertices{j};
    partFaces = vehicleData.allFaces{j};

    % Transform vertices: R_yaw_offset is applied in vehicle's local frame,
    % then Rot_path transforms this to world frame.
    partVertices_transformed = (Rot_effective * partVertices')' + P;

    partFaceColor = [0.7 0.7 0.7];
    if hasColors && ~isempty(vehicleData.allColors{j})
        colorVal = vehicleData.allColors{j};
        if isnumeric(colorVal) && (isequal(size(colorVal),[1 3]) || isequal(size(colorVal),[3 1]))
            partFaceColor = colorVal;
        elseif ischar(colorVal) || isstring(colorVal)
            partFaceColor = colorVal;
        else
            fprintf('  Warning: Invalid color format for part %d. Using default.\n', j);
        end
    end
    partFaceAlpha = 1.0;
    if hasOpacities && ~isempty(vehicleData.allOpacities{j})
        opacityVal = vehicleData.allOpacities{j};
        if isnumeric(opacityVal) && isscalar(opacityVal) && opacityVal >= 0 && opacityVal <= 1
            partFaceAlpha = opacityVal;
        else
             fprintf('  Warning: Invalid opacity value for part %d. Using default.\n', j);
        end
    end

    hVehiclePatches(j) = patch(axHandle, 'Vertices', partVertices_transformed, 'Faces', partFaces, ...
                              'FaceColor', partFaceColor, 'EdgeColor', 'none', 'FaceAlpha', partFaceAlpha, ...
                              'AmbientStrength', 0.4, 'DiffuseStrength', 0.7, ...
                              'SpecularStrength', 0.5, 'SpecularExponent', 15);
end
hold(axHandle, 'off');

% Initial Camera Setup
if cameraSettings.follow
    camPosVec = P - Vehicle_Forward * cameraSettings.distance + Vehicle_Up * cameraSettings.height;
    camTargetVec = P + Vehicle_Forward * cameraSettings.lookAhead;
    campos(axHandle, camPosVec);
    camtarget(axHandle, camTargetVec);
    camup(axHandle, Vehicle_Up); % Align camera up with vehicle's up
else
    if isfield(cameraSettings, 'fixedView') && numel(cameraSettings.fixedView)==2
        view(axHandle, cameraSettings.fixedView(1), cameraSettings.fixedView(2));
    else
        view(axHandle, 3); % Default 3D view
    end
end
camproj(axHandle, 'perspective'); % Use perspective projection
camva(axHandle, 25); % Set camera view angle (field of view)


fprintf('Initial plot complete. Starting animation...\n');
pause(1);

% --- Animation Loop ---
for i = 2:numRoutePoints
    P = routePositions(i,:);
    T_path = tangents(i,:);
    U_world = [0 0 1]; % Assuming Z is up for the world

    N_path = cross(U_world, T_path);
    if norm(N_path) < eps 
        if i > 1 && norm(cross(U_world, tangents(i-1,:))) > eps % Try to use previous non-vertical tangent for orientation
            T_prev = tangents(i-1,:);
            N_path = cross(U_world, T_prev);
             if norm(N_path) < eps % if previous was also vertical or zero
                N_path = cross(U_world,[1,0,0]); % Default if T_path is vertical, point N along Y
             end
        else % Default if T_path is vertical and no good previous tangent
            N_path = cross(U_world,[1,0,0]); % Default N to world Y if T_path is along Z
            if norm(N_path) < eps % if T_path was [1,0,0] this would fail, so cross with Y
                 N_path = cross(U_world,[0,1,0]);
            end
        end
    end
    N_path = N_path / (norm(N_path)+eps);
    
    Vehicle_Up = U_world; % Vehicle's Z axis aligns with world's Z
    Vehicle_Forward_temp = T_path; % Vehicle's "intended" forward direction is the path tangent

    Vehicle_Left = cross(Vehicle_Up, Vehicle_Forward_temp);
    if norm(Vehicle_Left) < eps % Forward and Up are parallel (vehicle moving vertically)
        % Maintain consistent left direction if possible, using previous orientation's left vector projection
        if i > 1
            T_prev_frame = Rot_effective_prev(1:3,1); % Previous vehicle X in world
            L_prev_frame = Rot_effective_prev(1:3,2); % Previous vehicle Y in world
            U_prev_frame = Rot_effective_prev(1:3,3); % Previous vehicle Z in world
            
            % If T_path is vertical, we want to keep Vehicle_Forward from spinning wildly.
            % Project previous forward onto XY plane if it's not zero
            prev_fwd_xy = [T_prev_frame(1), T_prev_frame(2), 0];
            if norm(prev_fwd_xy) > eps
                Vehicle_Forward_temp = prev_fwd_xy / norm(prev_fwd_xy); % Keep XY direction
            else % if previous forward was also vertical, default
                 Vehicle_Forward_temp = [1 0 0]; % Default to world X if truly vertical and no history
            end
            Vehicle_Left = cross(Vehicle_Up, Vehicle_Forward_temp);
        else
            Vehicle_Left = [0 1 0]; % Default if first point is vertical
        end
    end
    Vehicle_Left = Vehicle_Left / (norm(Vehicle_Left) + eps);
    Vehicle_Forward = cross(Vehicle_Left, Vehicle_Up);
    Vehicle_Forward = Vehicle_Forward / (norm(Vehicle_Forward) + eps);

    Rot_path = [Vehicle_Forward', Vehicle_Left', Vehicle_Up'];
    Rot_effective = Rot_path * R_yaw_offset;
    Rot_effective_prev = Rot_effective; % Store for next iteration if needed for vertical stability

    for j = 1:numParts
        originalPartVertices = vehicleData.allVertices{j};
        partVertices_transformed = (Rot_effective * originalPartVertices')' + P;
        
        if ishandle(hVehiclePatches(j))
            set(hVehiclePatches(j), 'Vertices', partVertices_transformed);
        else
            fprintf('Handle for part %d is invalid. Stopping animation for this part.\n', j);
        end
    end
    
    % Update Camera
    if cameraSettings.follow && ishandle(axHandle)
        camPosVec = P - Vehicle_Forward * cameraSettings.distance + Vehicle_Up * cameraSettings.height*1 + Vehicle_Left*cameraSettings.sideOffset*1;
        camTargetVec = P + Vehicle_Forward * cameraSettings.lookAhead;
        campos(axHandle, camPosVec);
        camtarget(axHandle, camTargetVec);
        camup(axHandle, Vehicle_Up); % Keep camera's up vector aligned
    end
    
    drawnow limitrate;
    pause(frameDelay);
    
    if ~ishandle(axHandle) || ~ishandle(ancestor(axHandle,'figure'))
        fprintf('Figure closed. Stopping animation.\n');
        break;
    end
end

fprintf('Animation finished.\n');

end
