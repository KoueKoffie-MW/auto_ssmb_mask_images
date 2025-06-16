function hVehiclePatch = plotVehicleOnRoad(roadStruct, vehicleMatFilePath, axHandle)
% Plots a vehicle patch (loaded from a .mat file) at the start of the road.
%
% Args:
%   roadStruct (struct): The 'road' structure output from createRoadSurfacePatch.
%                        Must contain at least road.vertices.
%   vehicleMatFilePath (string): Full path to the .mat file containing vehicle patch data.
%                                Expected variables: 'Vertices', 'Faces'.
%   axHandle (handle): Handle to the axes where the vehicle should be plotted.
%
% Returns:
%   hVehiclePatch (handle): Handle to the created vehicle patch object, or empty if failed.

hVehiclePatch = []; % Initialize return handle

% --- Input Validation ---
if nargin < 3 || ~isstruct(roadStruct) || ~isfield(roadStruct, 'vertices') || ...
   ~ischar(vehicleMatFilePath) && ~isstring(vehicleMatFilePath) || ...
   isempty(axHandle) || ~ishandle(axHandle) || ~strcmp(get(axHandle,'Type'), 'axes')
    error('Invalid input arguments. Requires road structure, vehicle .mat file path, and valid axes handle.');
end
if ~exist(vehicleMatFilePath, 'file')
    error('Vehicle .mat file not found: %s', vehicleMatFilePath);
end

% --- Load Vehicle Data ---
try
    fprintf('Loading vehicle data from: %s\n', vehicleMatFilePath);
    vehicleData = load(vehicleMatFilePath);
    % --- IMPORTANT: Adjust these variable names if they are different in your .mat file ---
    if isfield(vehicleData, 'Vertices') && isfield(vehicleData, 'Faces')
        vehicleVertices = vehicleData.Vertices;
        vehicleFaces = vehicleData.Faces;
        fprintf('  Vehicle data loaded (%d vertices, %d faces).\n', size(vehicleVertices,1), size(vehicleFaces,1));
    else
        error('Expected variables "Vertices" and "Faces" not found in %s.', vehicleMatFilePath);
    end
catch ME_load
    warning('Failed to load or process vehicle data from %s. Error: %s', vehicleMatFilePath, ME_load.message);
    return; % Exit function if loading fails
end

% --- Determine Starting Position and Orientation ---
if size(roadStruct.vertices, 1) < 4
    warning('Road structure does not have enough vertices to determine starting orientation. Placing vehicle at origin.');
    P0 = [0 0 0];
    Rot = eye(3); % No rotation
else
    % Start position: Midpoint of the first road edge
    L0 = roadStruct.vertices(1,:); 
    R0 = roadStruct.vertices(2,:); 
    P0 = (L0 + R0) / 2; 

    % Start direction (tangent): Vector from start midpoint to second midpoint
    L1 = roadStruct.vertices(3,:); 
    R1 = roadStruct.vertices(4,:); 
    P1 = (L1 + R1) / 2;
    T0 = P1 - P0;
    
    % Normalize tangent
    normT0 = norm(T0);
    if normT0 < eps
        warning('Start segment has zero length. Using default orientation [1 0 0].');
        T0 = [1 0 0];
        N0 = [0 1 0];
        U0 = [0 0 1];
    else
        T0 = T0 / normT0;
        % Normal vector (in XY plane, perpendicular to tangent)
        N0_xy = [-T0(2), T0(1), 0];
        normN0 = norm(N0_xy);
         if normN0 < eps % Handle vertical tangent case
             warning('Start tangent is vertical. Using default normal [1 0 0].');
             N0 = [1 0 0]; % Or choose another appropriate default normal
         else
             N0 = N0_xy / normN0;
         end
        % Up vector (perpendicular to both)
        U0 = cross(T0, N0);
        U0 = U0 / (norm(U0) + eps); % Normalize up vector
        % Recalculate N0 to ensure orthogonality if needed (optional)
        N0 = cross(U0, T0); 
    end
    
    % Create rotation matrix (columns are the new basis vectors)
    % Assumes vehicle model's forward is +X, left is +Y, up is +Z
    Rot = [T0', N0', U0']; 
end

% --- Transform Vehicle Vertices ---
% Assume vehicle vertices (vehicleVertices) are centered around [0,0,0] 
% in the MAT file and oriented along its local +X axis.
try
    % Rotate first, then translate
    % Vertices need to be transposed for matrix multiplication: Rot * V'
    % Result is transposed back and then translation vector P0 is added row-wise
    vehicleVertices_transformed = (Rot * vehicleVertices')' + P0; 
catch ME_transform
    warning('Failed to transform vehicle vertices. Error: %s', ME_transform.message);
    return;
end

% --- Plot Vehicle Patch ---
try
    fprintf('Plotting vehicle patch...\n');
    hold(axHandle, 'on'); % Ensure hold is on for the target axes
    hVehiclePatch = patch(axHandle, 'Vertices', vehicleVertices_transformed, 'Faces', vehicleFaces, ...
                          'FaceColor', [0.2 0.3 0.8], ... % Example blue color
                          'EdgeColor', 'none', ...
                          'DisplayName', 'Vehicle', ...
                          'AmbientStrength', 0.4, 'DiffuseStrength', 0.7, ...
                          'SpecularStrength', 0.5, 'SpecularExponent', 15); % Basic material
    hold(axHandle, 'off');
    fprintf('Vehicle patch plotted successfully.\n');
catch ME_patch
     warning('Failed to plot vehicle patch. Error: %s', ME_patch.message);
     hVehiclePatch = []; % Ensure return is empty on failure
end

end
