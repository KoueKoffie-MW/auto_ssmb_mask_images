function vdynXYplotJan_enhanced(axHandleProvided, vehGeom, InertCGDisp, InertCGAng, InertCGVel, delta, ...
                                w, a, b, ... % Vehicle dimensions for hardpoints
                                tireF, extTireF, tireFNorm, ... % Tire forces
                                vehRef, extRef, ... % Reference path (optional)
                                vehStats, extStats, ... % Vehicle stats for text box (optional)
                                velNorm, ... % Normalization for velocity vector display
                                vehicleYawOffsetDegrees, cameraSettings, frameDelay)
% vdynXYplotJan_enhanced Displays a 3D view of a vehicle in motion on a pre-rendered road.
% Adapts original vdynXYplotJan for use with createRoadSurfacePatch and animateVehicle features.
%
% Args:
%   axHandleProvided (handle): Handle to the axes where road/terrain is plotted.
%   vehGeom (struct): Structure containing vehicle geometry (multi-part).
%                     Expected fields: vehGeom.Vehicle.vertices{partIdx}, .faces{partIdx}, .colors{partIdx}, .opacities{partIdx}
%                                      vehGeom.Wheel.vertices{partIdx}, .faces{partIdx}, .colors{partIdx}, .opacities{partIdx}
%   InertCGDisp (1x3 vector): Inertial CG displacement [X, Y, Z].
%   InertCGAng (1x3 vector): Inertial CG Euler angles [Roll, Pitch, Yaw] in radians. Order ZYX (Yaw, Pitch, Roll).
%   InertCGVel (1x3 vector): Inertial CG velocity [Vx, Vy, Vz].
%   delta (1x4 vector): Steering angles for wheels [FL, FR, RL, RR] in radians.
%   w, a, b (scalars): Vehicle wheelbase/trackwidth parameters for hardpoints.
%   tireF (2x4 matrix): Tire forces [Fx; Fy] for each wheel.
%   extTireF (boolean): Flag to display tire forces.
%   tireFNorm (scalar): Normalization factor for tire force display.
%   vehRef (1x2 or 1x3 vector): Reference path data (optional).
%   extRef (boolean): Flag to display reference path.
%   vehStats (vector): Vehicle stats for display (e.g., [engineRPM, gear]).
%   extStats (boolean): Flag to display vehicle stats.
%   velNorm (scalar): Normalization factor for velocity vector display.
%   vehicleYawOffsetDegrees (scalar): Additional yaw for the vehicle (degrees).
%   cameraSettings (struct): Camera control settings (see animateVehicle).
%   frameDelay (scalar): Pause duration after each frame update.

% --- Persistent Variables for Plot Handles ---
persistent figH axH pathH VehDispHistX VehDispHistY VehDispHistZ vehVelArrowH ...
           VehRefHistX VehRefHistY VehRefHistZ pathRefH txtbxHndl ...
           tireFLFxArrowH tireFRFxArrowH tireRLFxArrowH tireRRFxArrowH ...
           tireFLFyArrowH tireFRFyArrowH tireRLFyArrowH tireRRFyArrowH ...
           hVehiclePatches hWheelPatches ...
           R_yaw_offset_3D Rot_effective_prev % Store previous effective rotation for stability

% --- Initialize or Use Provided Axes ---
if isempty(axH) || ~ishandle(axH) || (exist('axHandleProvided', 'var') && ishandle(axHandleProvided) && axH ~= axHandleProvided)
    if ~(exist('axHandleProvided', 'var') && ishandle(axHandleProvided))
        disp('No valid axes handle provided, creating new figure for vdynXYplotJan_enhanced.');
        figH = figure('Name','Vehicle Dynamics 3D View','NumberTitle','off','Color','w');
        axH  = axes(figH);
    else
        axH = axHandleProvided;
        figH = ancestor(axH, 'figure');
        disp('Using provided axes handle for vdynXYplotJan_enhanced.');
    end
    
    hold(axH, 'on');
    xlabel(axH, 'X (m)'); ylabel(axH, 'Y (m)'); zlabel(axH, 'Z (m)');
    axis(axH, 'equal'); % Important for non-distorted view
    grid(axH, 'on');
    
    % Initialize history
    VehDispHistX = []; VehDispHistY = []; VehDispHistZ = [];
    VehRefHistX = []; VehRefHistY = []; VehRefHistZ = [];

    % Pre-calculate fixed yaw offset rotation matrix (around vehicle's Z-axis)
    yawOffsetRad = deg2rad(vehicleYawOffsetDegrees);
    R_yaw_offset_3D = [cos(yawOffsetRad) -sin(yawOffsetRad) 0;
                       sin(yawOffsetRad)  cos(yawOffsetRad) 0;
                       0                  0                 1];

    % --- Create Vehicle Body Patches ---
    numVehicleParts = 0;
    if isfield(vehGeom, 'Vehicle') && isfield(vehGeom.Vehicle, 'vertices') && iscell(vehGeom.Vehicle.vertices)
        numVehicleParts = numel(vehGeom.Vehicle.vertices);
    end
    if numVehicleParts == 0
        warning('Vehicle geometry is missing or invalid in vehGeom.Vehicle.vertices.');
        hVehiclePatches = gobjects(0);
    else
        hVehiclePatches = gobjects(numVehicleParts, 1);
        for i = 1:numVehicleParts
            partColor = [0.7 0.7 0.7]; % Default color
            partAlpha = 1.0;
            if isfield(vehGeom.Vehicle, 'colors') && i <= numel(vehGeom.Vehicle.colors) && ~isempty(vehGeom.Vehicle.colors{i})
                partColor = vehGeom.Vehicle.colors{i};
            end
            if isfield(vehGeom.Vehicle, 'opacities') && i <= numel(vehGeom.Vehicle.opacities) && ~isempty(vehGeom.Vehicle.opacities{i})
                partAlpha = vehGeom.Vehicle.opacities{i};
            end
            hVehiclePatches(i) = patch(axH, 'Faces', vehGeom.Vehicle.faces{i}, ...
                                       'Vertices', vehGeom.Vehicle.vertices{i}, ... % Initial dummy vertices
                                       'FaceColor', partColor, 'FaceAlpha', partAlpha, ...
                                       'EdgeColor', 'none', 'FaceLighting', 'gouraud', ...
                                       'AmbientStrength', 0.3, 'DiffuseStrength', 0.8, ...
                                       'SpecularStrength', 0.9, 'SpecularExponent', 25, ...
                                       'BackFaceLighting', 'reverselit');
        end
    end

    % --- Create Wheel Patches ---
    % Wheels: FL, FR, RL, RR (Indices 1, 2, 3, 4)
    numWheels = 4; 
    numWheelPartsPerWheel = 0;
    if isfield(vehGeom, 'Wheel') && isfield(vehGeom.Wheel, 'vertices') && iscell(vehGeom.Wheel.vertices)
        numWheelPartsPerWheel = numel(vehGeom.Wheel.vertices); % Assuming all wheels have same number of parts
    end

    if numWheelPartsPerWheel == 0
        warning('Wheel geometry is missing or invalid in vehGeom.Wheel.vertices');
        hWheelPatches = gobjects(0);
    else
        hWheelPatches = gobjects(numWheels, numWheelPartsPerWheel);
        for i = 1:numWheels % FL, FR, RL, RR
            for ii = 1:numWheelPartsPerWheel
                partColor = [0.2 0.2 0.2]; % Default dark grey for wheels
                partAlpha = 1.0;
                 if isfield(vehGeom.Wheel, 'colors') && ii <= numel(vehGeom.Wheel.colors) && ~isempty(vehGeom.Wheel.colors{ii})
                    partColor = vehGeom.Wheel.colors{ii};
                end
                if isfield(vehGeom.Wheel, 'opacities') && ii <= numel(vehGeom.Wheel.opacities) && ~isempty(vehGeom.Wheel.opacities{ii})
                    partAlpha = vehGeom.Wheel.opacities{ii};
                end
                % Initial dummy vertices for wheel parts
                hWheelPatches(i,ii) = patch(axH, 'Faces', vehGeom.Wheel.faces{ii}, ...
                                            'Vertices', vehGeom.Wheel.vertices{ii}, ... 
                                            'FaceColor', partColor, 'FaceAlpha', partAlpha, ...
                                            'EdgeColor', 'none', 'FaceLighting', 'gouraud', ...
                                            'AmbientStrength', 0.3, 'DiffuseStrength', 0.8, ...
                                            'SpecularStrength', 0.9, 'SpecularExponent', 25, ...
                                            'BackFaceLighting', 'reverselit');
            end
        end
    end
    
    % --- Initialize Path Plot ---
    pathH = plot3(axH, NaN, NaN, NaN, 'k-', 'LineWidth', 1.5, 'DisplayName', 'CG Path'); % For CG trajectory
    if extRef
        pathRefH = plot3(axH, NaN, NaN, NaN, 'r--', 'LineWidth', 1, 'DisplayName', 'Reference Path');
    end

    % --- Initialize Arrow Handles (initially not visible or at origin) ---
    arrowProps = {'LineWidth',2,'HeadLength',8,'HeadWidth',8,'HeadStyle','cback1'};
    forceArrowProps = {'LineWidth',1.5,'HeadLength',6,'HeadWidth',6,'HeadStyle','vback3'};
    
    vehVelArrowH = annotation(figH,'arrow',[0.01 0.01],[0.01 0.01], 'Color','g', arrowProps{:}, 'LineStyle', 'none'); % Placeholder
    
    if extTireF
        tireFLFxArrowH = annotation(figH,'arrow',[0.01 0.01],[0.01 0.01], 'Color','b', forceArrowProps{:}, 'LineStyle', 'none');
        tireFRFxArrowH = annotation(figH,'arrow',[0.01 0.01],[0.01 0.01], 'Color','b', forceArrowProps{:}, 'LineStyle', 'none');
        tireRLFxArrowH = annotation(figH,'arrow',[0.01 0.01],[0.01 0.01], 'Color','b', forceArrowProps{:}, 'LineStyle', 'none');
        tireRRFxArrowH = annotation(figH,'arrow',[0.01 0.01],[0.01 0.01], 'Color','b', forceArrowProps{:}, 'LineStyle', 'none');
        
        tireFLFyArrowH = annotation(figH,'arrow',[0.01 0.01],[0.01 0.01], 'Color','m', forceArrowProps{:}, 'LineStyle', 'none'); % Magenta for Fy
        tireFRFyArrowH = annotation(figH,'arrow',[0.01 0.01],[0.01 0.01], 'Color','m', forceArrowProps{:}, 'LineStyle', 'none');
        tireRLFyArrowH = annotation(figH,'arrow',[0.01 0.01],[0.01 0.01], 'Color','m', forceArrowProps{:}, 'LineStyle', 'none');
        tireRRFyArrowH = annotation(figH,'arrow',[0.01 0.01],[0.01 0.01], 'Color','m', forceArrowProps{:}, 'LineStyle', 'none');
    end

    % --- Text Box for Stats ---
    if extStats
        dim = [0.15,0.8,0.25,0.1]; % Relative to figure
        txtbxHndl = annotation(figH,'textbox',dim,'String','Initializing...','FitBoxToText','on', 'BackgroundColor', [0.95 0.95 0.95], 'FaceAlpha', 0.7);
    end
    
    % --- Initial Camera Setup (from animateVehicle logic) ---
    if cameraSettings.follow
        camproj(axH, 'perspective');
        camva(axH, cameraSettings.fov); % Use FOV from cameraSettings
    else % Fixed view
        if isfield(cameraSettings, 'fixedView') && numel(cameraSettings.fixedView)==2
            view(axH, cameraSettings.fixedView(1), cameraSettings.fixedView(2));
        elseif isfield(cameraSettings, 'fixedView') && numel(cameraSettings.fixedView)==3 % If position is given
             campos(axH, cameraSettings.fixedView);
        else
            view(axH, 30, 20); % Default fixed 3D view
        end
        camproj(axH, 'perspective'); % Still use perspective for fixed view
        camva(axH, 45); % Default FOV for fixed view
    end
    lighting(axH, 'gouraud'); % or phong
    if ~any(ishandle(findall(axH,'Type','Light'))) % Add a light if none exists from createRoadSurfacePatch
        camlight(axH, 'headlight');
    end
    Rot_effective_prev = eye(3); % Initialize
end

% --- Update CG History ---
VehDispHistX = [VehDispHistX, InertCGDisp(1)];
VehDispHistY = [VehDispHistY, InertCGDisp(2)];
VehDispHistZ = [VehDispHistZ, InertCGDisp(3)];
set(pathH, 'XData', VehDispHistX, 'YData', VehDispHistY, 'ZData', VehDispHistZ);

if extRef && ~isempty(vehRef)
    VehRefHistX = [VehRefHistX, vehRef(1)];
    VehRefHistY = [VehRefHistY, vehRef(2)];
    if numel(vehRef) >=3
        VehRefHistZ = [VehRefHistZ, vehRef(3)];
        set(pathRefH, 'XData', VehRefHistX, 'YData', VehRefHistY, 'ZData', VehRefHistZ);
    else
        set(pathRefH, 'XData', VehRefHistX, 'YData', VehRefHistY); % 2D ref path
    end
end

% --- Calculate Vehicle Orientation ---
% InertCGAng: [Roll, Pitch, Yaw] in ZYX order for eul2rotm
% R_sim_orientation is rotation from World to Vehicle Body frame
R_sim_orientation = eul2rotm([InertCGAng(3), InertCGAng(2), InertCGAng(1)], 'ZYX');

% Rot_effective transforms from Vehicle's design frame (after yawOffset) to World frame
Rot_effective = R_sim_orientation * R_yaw_offset_3D; 

% --- Update Vehicle Body Patches ---
P_cg = InertCGDisp(1:3)'; % Ensure column vector for CG position
if ~isempty(hVehiclePatches) && all(ishandle(hVehiclePatches))
    for i = 1:numel(hVehiclePatches)
        originalVertices = vehGeom.Vehicle.vertices{i};
        % Vertices are defined relative to CG in vehicle's design frame
        transformedVertices = (Rot_effective * originalVertices')' + P_cg';
        set(hVehiclePatches(i), 'Vertices', transformedVertices);
    end
end

% --- Update Wheel Patches (including steering and rotation) ---
% Wheel positions relative to CG (from vehicle parameters w, a, b)
% Assuming standard Z-up vehicle frame: X-fwd, Y-left, Z-up
% Wheel center Z coordinate is often vehGeom.Wheel.radius or similar.
% For simplicity, using hardpoints for XY and assuming wheel Z relative to CG.
wheelRadius = vehGeom.Wheel.radius; % Assuming this field exists or use a default
wheel_Z_offset_from_CG = -InertCGDisp(3) + wheelRadius; % Example: if CG Z is at ground, this is wheelRadius. Adjust if CG Z is not ground.
% This needs to be more robust, e.g. from suspension, or assume fixed offset from CG's Z for visualization.
% For now, let's assume wheel Z is defined in vehGeom.Wheel.vertices{ii} relative to wheel center,
% and posWheel gives wheel center relative to CG.

% Position of the tire centers relative to CG in vehicle frame [X, Y, Z]
% X: fwd, Y: left, Z: up
posWheel_vehicleFrame = [ a, -w/2, wheel_Z_offset_from_CG;  % FL
                          a,  w/2, wheel_Z_offset_from_CG;  % FR
                         -b, -w/2, wheel_Z_offset_from_CG;  % RL
                         -b,  w/2, wheel_Z_offset_from_CG]; % RR

if ~isempty(hWheelPatches) && all(ishandle(hWheelPatches(:)))
    for i = 1:numWheels % FL, FR, RL, RR
        wheelSteerAngle = delta(i);
        R_wheel_steer = trotz(rad2deg(wheelSteerAngle)); % Rotation matrix for steering (around Z)

        % Wheel rolling rotation (visual only, not from dynamics directly here)
        % vehSpeed = norm(InertCGVel(1:2)); % Planar speed
        % rollAngle = - (VehDispHistX(end) / wheelRadius); % Simplified rolling based on distance
        % R_wheel_roll = troty(rad2deg(rollAngle)); % Rotation around Y for rolling

        for ii = 1:size(hWheelPatches,2) % Parts per wheel
            originalWheelPartVertices = vehGeom.Wheel.vertices{ii};
            
            % 1. Apply steering rotation to wheel part (around wheel's Z axis)
            vertices_steered = (R_wheel_steer * originalWheelPartVertices')';
            
            % 2. Apply rolling rotation (around wheel's Y axis) - OPTIONAL VISUALIZATION
            % vertices_rolled_steered = (R_wheel_roll * vertices_steered')';
            vertices_rolled_steered = vertices_steered; % Skipping roll for now

            % 3. Translate to wheel center in vehicle frame
            vertices_at_wheel_center_vehicle_frame = vertices_rolled_steered + posWheel_vehicleFrame(i,:);
            
            % 4. Transform to world frame (vehicle orientation + CG position)
            transformedWheelPartVertices = (Rot_effective * vertices_at_wheel_center_vehicle_frame')' + P_cg';
            set(hWheelPatches(i,ii), 'Vertices', transformedWheelPartVertices);
        end
    end
end

% --- Update Arrows (Velocity and Tire Forces) ---
% Need to convert arrow positions from data units to normalized figure units for 'annotation'
% This is complex. For 3D, it's better to use plot3 for arrows or quiver3.
% For now, let's skip detailed arrow updates in 3D via 'annotation' as it's tricky.
% Placeholder: if you have a 'draw3DArrow' function, use it.
% Or, update the existing 2D annotation arrows if still desired for a HUD-like effect.

% --- Update Velocity Vector (using a simple line for 3D representation) ---
if ishandle(vehVelArrowH) && strcmp(get(vehVelArrowH,'Type'),'line') % If we change it to a line
    velStart = P_cg';
    velEnd = P_cg' + InertCGVel(1:3) * (max(1,sum(sqrt(InertCGVel.^2)))/velNorm); % Normalized length
    set(vehVelArrowH, 'XData', [velStart(1) velEnd(1)], ...
                      'YData', [velStart(2) velEnd(2)], ...
                      'ZData', [velStart(3) velEnd(3)], 'Color', 'g', 'LineWidth', 2);
elseif ishandle(vehVelArrowH) % If it's still an annotation, try to hide/update simply
     set(vehVelArrowH, 'LineStyle', 'none'); % Hide if not properly implemented for 3D
end


% --- Update Tire Force Arrows (complex in 3D with annotation) ---
% This section would need significant rework for true 3D force vector display.
% The original 'drawArrow' and annotation are 2D figure-based.
% For now, disabling the force arrow updates if they are annotations.
if extTireF
    if ishandle(tireFLFxArrowH) && strcmp(get(tireFLFxArrowH,'Type'),'annotation')
        set(tireFLFxArrowH, 'LineStyle', 'none'); set(tireFRFxArrowH, 'LineStyle', 'none');
        set(tireRLFxArrowH, 'LineStyle', 'none'); set(tireRRFxArrowH, 'LineStyle', 'none');
        set(tireFLFyArrowH, 'LineStyle', 'none'); set(tireFRFyArrowH, 'LineStyle', 'none');
        set(tireRLFyArrowH, 'LineStyle', 'none'); set(tireRRFyArrowH, 'LineStyle', 'none');
    end
    % To implement 3D tire forces:
    % 1. Get wheel contact points (hardpoints) in 3D world frame.
    %    [FL_hp,FR_hp,RL_hp,RR_hp] = hardpoints3D(P_cg, Rot_effective, w, a, b, wheelRadius);
    % 2. Transform tire forces (Fx, Fy) from tire frame to world frame.
    %    Fx_world = Rot_effective_wheel * [tireF_x; 0; 0];
    %    Fy_world = Rot_effective_wheel * [0; tireF_y; 0];
    %    (Rot_effective_wheel includes vehicle orientation and wheel steer)
    % 3. Plot using quiver3 or plot3 from hardpoint to (hardpoint + ForceVector_world).
end


% --- Update Text Box ---
if extStats && ishandle(txtbxHndl)
    vehSpeed_kmh = norm(InertCGVel(1:2)) * 3.6; % Planar speed in km/h
    str = {['Speed: ' sprintf('%.0f km/h', vehSpeed_kmh)], ...
           ['Engine: ' sprintf('%4.0f RPM', vehStats(1))], ... % Assuming vehStats(1) is RPM
           ['Gear: ' sprintf('%d', round(vehStats(2)))]}; % Assuming vehStats(2) is Gear
    set(txtbxHndl, 'String', str);
end

% --- Update Camera ---
if cameraSettings.follow && ishandle(axH)
    % Vehicle's current forward and up vectors in world frame
    Vehicle_Forward_world = Rot_effective(:,1); % X-axis of Rot_effective
    Vehicle_Up_world      = Rot_effective(:,3); % Z-axis of Rot_effective
    
    camPosVec = P_cg - Vehicle_Forward_world * cameraSettings.distance + Vehicle_Up_world * cameraSettings.height;
    camTargetVec = P_cg + Vehicle_Forward_world * cameraSettings.lookAhead;
    
    campos(axH, camPosVec');
    camtarget(axH, camTargetVec');
    camup(axH, Vehicle_Up_world');
end
Rot_effective_prev = Rot_effective; % Store for potential future use (e.g. stabilizing vertical motion orientation)

% --- Pause and Redraw ---
drawnow limitrate; % limitrate can help performance
pause(frameDelay);

% --- Check if figure is still open ---
if ~ishandle(axH) || ~ishandle(figH)
    disp('Figure closed. Stopping animation.');
    % Clear persistent variables if needed, or let them be cleared on next function call if figure is gone.
    clearvars -persistent figH axH pathH VehDispHistX VehDispHistY VehDispHistZ vehVelArrowH ...
           VehRefHistX VehRefHistY VehRefHistZ pathRefH txtbxHndl ...
           tireFLFxArrowH tireFRFxArrowH tireRLFxArrowH tireRRFxArrowH ...
           tireFLFyArrowH tireFRFyArrowH tireRLFyArrowH tireRRFyArrowH ...
           hVehiclePatches hWheelPatches R_yaw_offset_3D Rot_effective_prev;
    return;
end

end

% Helper for Z-axis rotation (used for steering)
function Rz = trotz(angle_deg)
    a = deg2rad(angle_deg);
    Rz = [cos(a) -sin(a) 0; sin(a) cos(a) 0; 0 0 1];
end

% Helper for Y-axis rotation (can be used for wheel rolling visualization)
function Ry = troty(angle_deg)
    a = deg2rad(angle_deg);
    Ry = [cos(a) 0 sin(a); 0 1 0; -sin(a) 0 cos(a)];
end
