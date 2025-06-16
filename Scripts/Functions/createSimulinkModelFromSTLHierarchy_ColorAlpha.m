function createSimulinkModelFromSTLHierarchy_ColorAlpha(rootDir, modelName, useAbsolutePaths)
% Creates a Simulink model using smnew, mirroring a directory structure 
% using standard Subsystems modified with Connection Ports ('nesl_utility/Connection Port') 
% for organization. Connects all solids (inside subsystems) rigidly through 
% these ports to a central origin frame at the top level. 
% Applies colors AND opacity based on a companion CSV file.
% Offers option for absolute or relative STL file paths.
% Uses correct parameters: ExtGeomFileName, GraphicType='FromGeometry', GraphicDiffuseColor, 
% GraphicOpacity, UnitType='Custom', BasedOnType='Density', InertiaType='PointMass', Mass='0'.
% Implements updated subsystem creation logic with SimulationCommand update.
% Names internal connection port 'Base'. Uses confirmed port handles.
% Uses a TWO-PASS approach with corrected connection logic in Pass 2.
%
% Assumes 'color_alpha_data.csv' exists in rootDir with columns like:
% 'RelativeFilePath', 'sRGB_R', 'sRGB_G', 'sRGB_B', 'Alpha'
%
% Args:
%   rootDir (string): The path to the root directory containing the
%                     exported STL files, subdirectories, and the CSV
%                     (e.g., 'C:/path/to/project/Export_STL_With_Color').
%   modelName (string): The desired name for the new Simulink model.
%   useAbsolutePaths (logical): Optional. If true (default), uses absolute paths 
%                               for STL files. If false, uses paths relative 
%                               to rootDir.

% --- Constants ---
CSV_FILENAME = 'color_alpha_data.csv'; 
DEFAULT_SRGBA_COLOR = [0, 0, 0, 1]; % Default RGBA (Opaque gray)
CONN_PORT_NAME = 'Base'; % Use specific name 'Base' for the connection port
CONN_PORT_LIB_PATH = 'nesl_utility/Connection Port'; % Library path for Connection Port

% --- Input Validation ---
if ~exist(rootDir, 'dir')
    error('Specified root directory does not exist: %s', rootDir);
end
if nargin < 2 || isempty(modelName)
    modelName = 'Multibody_Model_From_STL_ColorAlpha';
    fprintf('No model name specified, using default: %s\n', modelName);
end
if nargin < 3 % Default to using absolute paths if not specified
    useAbsolutePaths = true; 
    fprintf('Path type not specified, using default: Absolute Paths\n');
end
if ~islogical(useAbsolutePaths) && ~isnumeric(useAbsolutePaths)
     warning('useAbsolutePaths should be logical (true/false). Defaulting to true.');
     useAbsolutePaths = true;
end
useAbsolutePaths = logical(useAbsolutePaths); % Ensure it's logical

modelName = matlab.lang.makeValidName(modelName);

% --- Read Color and Alpha Data from CSV ---
csvPath = fullfile(rootDir, CSV_FILENAME);
colorMap = containers.Map('KeyType','char', 'ValueType','any'); % Map stores [R,G,B,A]

% Set the correct Alpha column header name based on user confirmation
alphaColumnHeader = 'Alpha'; 

if exist(csvPath, 'file')
    try
        fprintf('Reading color & alpha data from: %s\n', csvPath);
        opts = detectImportOptions(csvPath);
        numericCols = {'sRGB_R', 'sRGB_G', 'sRGB_B', alphaColumnHeader};
        
        if ~ismember(alphaColumnHeader, opts.VariableNames)
             warning('Alpha column header "%s" not found in CSV. Opacity will not be set from CSV.', alphaColumnHeader);
             numericCols = {'sRGB_R', 'sRGB_G', 'sRGB_B'};
             alphaColumnHeader = ''; 
        else
             fprintf('Found Alpha column: "%s"\n', alphaColumnHeader);
        end
        
        opts = setvartype(opts, numericCols, 'double');
        opts = setvartype(opts, 'RelativeFilePath', 'char'); 
        colorAlphaData = readtable(csvPath, opts);
        
        for i = 1:height(colorAlphaData)
            key = strrep(colorAlphaData.RelativeFilePath{i}, '\', '/'); 
            if ~isempty(alphaColumnHeader) && ismember(alphaColumnHeader, colorAlphaData.Properties.VariableNames)
                 alphaValue = max(0.0, min(1.0, colorAlphaData.(alphaColumnHeader)(i)));
                 value = [colorAlphaData.sRGB_R(i), colorAlphaData.sRGB_G(i), colorAlphaData.sRGB_B(i), alphaValue];
            else 
                 value = [colorAlphaData.sRGB_R(i), colorAlphaData.sRGB_G(i), colorAlphaData.sRGB_B(i)];
            end
            colorMap(key) = value;
        end
        fprintf('Successfully loaded and mapped color/alpha data for %d entries.\n', height(colorAlphaData));
    catch ME_csv
        warning('Could not read or parse CSV file "%s". Using default colors/opacity. Error: %s', csvPath, ME_csv.message);
        colorMap = containers.Map('KeyType','char', 'ValueType','any'); 
    end
else
    warning('Color CSV file not found at: %s. Using default colors/opacity.', csvPath);
end

% --- Setup using smnew ---
disp(['Creating Simulink model using smnew: ', modelName]);
% Ensure required libraries are loaded
if ~bdIsLoaded('sm_lib'), try load_system('sm_lib'); disp('Loaded sm_lib.'); catch ME, error('Simscape Multibody (sm_lib) could not be loaded. Error: %s', ME.message); end; end
if ~bdIsLoaded('nesl_utility'), try load_system('nesl_utility'); disp('Loaded nesl_utility.'); catch ME, error('Simscape Utilities (nesl_utility) could not be loaded. Error: %s', ME.message); end; end % Ensure nesl_utility is loaded for Connection Port
close_system(modelName, 0); 

try
    % *** Use smnew to create the model ***
    hModel = smnew(modelName); 
    open_system(modelName);
    modelPath = getfullname(hModel);
    disp(['Model created with smnew: ', modelPath]);
catch ME_smnew
     error('Failed to create model using smnew(''%s''). Error: %s', modelName, ME_smnew.message);
end

% --- Find Existing World Frame and Add Central Assembly Origin ---
disp('Finding World Frame block created by smnew...');
assemblyOriginPath = [modelPath, '/AssemblyOrigin']; % Name for our central transform
hAssemblyOrigin = []; % Initialize handle
hWorldFrame = [];     % Initialize handle

try
    % Find World Frame block by its ReferenceBlock parameter
    hWorldFrame = find_system(modelPath, 'SearchDepth', 1, 'LookUnderMasks', 'on', 'FollowLinks', 'on', 'ReferenceBlock', 'sm_lib/Frames and Transforms/World Frame');
    
    if isempty(hWorldFrame)
        error('Could not find the "World Frame" block created by smnew.');
    elseif length(hWorldFrame) > 1
         warning('Found multiple blocks referencing "sm_lib/Frames and Transforms/World Frame". Using the first one found: %s', hWorldFrame{1});
         hWorldFrame = hWorldFrame{1}; 
    else
         hWorldFrame = hWorldFrame{1}; 
    end
    disp(['Found World Frame block: ', hWorldFrame]);

    % Add our central Rigid Transform block
    hAssemblyOrigin = add_block('sm_lib/Frames and Transforms/Rigid Transform', assemblyOriginPath, 'Position', [250, 50, 300, 100]); 
    disp(['Added AssemblyOrigin block: ', assemblyOriginPath]);
    
    % --- Connect World Frame to AssemblyOrigin ---
    disp('Connecting World Frame to AssemblyOrigin...');
    worldFramePorts = get_param(hWorldFrame, 'PortHandles');
    originPorts = get_param(hAssemblyOrigin, 'PortHandles');
    
    % Use the correct port names identified from previous debugging
    worldFollowerPortName = 'RConn'; % World Frame 'F' port
    originBasePortName = 'LConn';    % AssemblyOrigin 'B' port
    
    if ~isfield(worldFramePorts, worldFollowerPortName) || ~isfield(originPorts, originBasePortName)
         error('Could not retrieve expected port handles (%s/%s) for World Frame or AssemblyOrigin.', worldFollowerPortName, originBasePortName);
    end
    worldFollowerPortHandle = worldFramePorts.(worldFollowerPortName); 
    originBasePortHandle = originPorts.(originBasePortName);

    % Connect World Frame 'F' port to AssemblyOrigin 'B' port
    add_line(modelPath, worldFollowerPortHandle, originBasePortHandle, 'autorouting', 'on');
    disp('Connected World Frame to AssemblyOrigin.');
    
catch ME_connect_or_debug % Catch errors during find, add, or connection
    close_system(modelName, 0); % Clean up 
    error('Failed during block finding, adding, or connecting central blocks. Error: %s', ME_connect_or_debug.message);
end

% --- Data structure to store created subsystems and solids ---
subsystemData = struct('Path', {}, 'InternalPortPath', {}, 'SolidBlockPaths', {}); 

% --- PASS 1: Create Hierarchy and Blocks (No Connections Yet) ---
disp('--- Pass 1: Creating hierarchy and blocks ---');
if isempty(hAssemblyOrigin) || ~ishandle(hAssemblyOrigin)
     error('AssemblyOrigin block handle is invalid. Cannot proceed.'); 
else
    disp(['Processing directory: ', rootDir]);
    % Start the recursive processing for PASS 1
    subsystemData = createHierarchyAndBlocks(rootDir, modelPath, rootDir, colorMap, DEFAULT_SRGBA_COLOR, modelPath, useAbsolutePaths, CONN_PORT_NAME, CONN_PORT_LIB_PATH, subsystemData); 
end

% --- PASS 2: Connect Blocks ---
disp('--- Pass 2: Connecting blocks ---');
if isempty(hAssemblyOrigin) || ~ishandle(hAssemblyOrigin)
     error('AssemblyOrigin block handle is invalid. Cannot proceed with connections.'); 
else
    % Get the handle for the AssemblyOrigin's Follower port ('F') once
    assemblyOriginPorts = get_param(hAssemblyOrigin, 'PortHandles');
    assemblyOriginFollowerPortName = 'RConn'; % AssemblyOrigin 'F' port
    if ~isfield(assemblyOriginPorts, assemblyOriginFollowerPortName)
        error('Could not find expected Follower port handle ("%s") for AssemblyOrigin block.', assemblyOriginFollowerPortName);
    else
        assemblyOriginFollowerPort = assemblyOriginPorts.(assemblyOriginFollowerPortName); % 'F' port handle
        
        % Connect AssemblyOrigin to Top-Level Subsystems
        disp('Connecting AssemblyOrigin to top-level created subsystems...');
        % Get paths of subsystems created in Pass 1
        createdSubsystemPaths = {subsystemData.Path};
        % Filter to get only top-level subsystems (those directly under modelPath)
        topLevelCreatedSubs = {};
        for k=1:length(createdSubsystemPaths)
             % Check if the parent path is exactly the model path
             parentPath = get_param(createdSubsystemPaths{k},'Parent');
             if strcmp(parentPath, modelPath)
                 topLevelCreatedSubs{end+1} = createdSubsystemPaths{k};
             end
        end

        for k=1:length(topLevelCreatedSubs)
            subsystemPath = topLevelCreatedSubs{k};
            subsystemName = get_param(subsystemPath,'Name'); % Get name for display
            try
                subsystemPorts = get_param(subsystemPath, 'PortHandles');
                externalPortName = 'LConn'; % Assume external port is LConn
                if isfield(subsystemPorts, externalPortName) && ~isempty(subsystemPorts.(externalPortName))
                     if isscalar(subsystemPorts.(externalPortName))
                        externalSubsystemPortHandle = subsystemPorts.(externalPortName);
                     else
                        externalSubsystemPortHandle = subsystemPorts.(externalPortName)(1); 
                     end
                     
                     disp(['  Connecting AssemblyOrigin/F to external port ', externalPortName, ' of ', subsystemName]);
                     add_line(modelPath, assemblyOriginFollowerPort, externalSubsystemPortHandle, 'autorouting', 'on');
                 else
                      warning('Could not find expected external port handle field "%s" on subsystem %s. Skipping connection.', externalPortName, subsystemPath);
                 end
            catch ME_conn_sub
                 warning('Error connecting AssemblyOrigin to subsystem %s. Error: %s', subsystemPath, ME_conn_sub.message);
            end
        end

        % Connect internal components starting from each top-level created subsystem
        disp('Connecting internal ports and solids...');
        for k=1:length(topLevelCreatedSubs)
             connectInternalsRecursive(topLevelCreatedSubs{k}, CONN_PORT_NAME); 
        end

    end
end


% --- Final Auto-arrange & Save ---
try Simulink.BlockDiagram.arrangeSystem(modelPath); disp('Auto-arranged top level.'); set_param(modelPath, 'ZoomFactor', 'FitSystem'); catch ME, warning('Could not auto-arrange system. Error: %s', ME.message); end
save_system(modelName); disp(['Model saved as: ', modelName, '.slx']);
if ~useAbsolutePaths
    disp('NOTE: Relative paths used for STL files. Ensure MATLAB path or working directory is set correctly when running the model.');
end
% close_system(modelName);

end

% --- Helper Function: PASS 1 - Create Hierarchy and Blocks ---
function subsystemData = createHierarchyAndBlocks(currentDir, modelPath, baseRootDir, colorMap, defaultRgbaColor, currentSystemPath, useAbsolutePaths, connPortName, connPortLibPath, subsystemData)
% Processes directories recursively, creating standard Subsystems with Connection Ports.
% Places File Solid blocks INSIDE these subsystems and configures them.
% NO connections are made in this pass.
% Returns updated subsystemData structure.

contents = dir(currentDir);

% Positioning variables for items INSIDE subsystems
xPosSubsystem = 50; % Position for nested subsystems (relative to parent)
xPosConnPort = 20;  % Position for Connection Port inside subsystem
xPosSolid = 100;    % Position for solids within the subsystem (right of Conn Port)
yPos = 50;
ySpacing = 80; 
itemCount = 0; % Counter for vertical positioning within the current subsystem level

currentSubsystemSolids = {}; % Cell array to store solid block paths for this level

for i = 1:length(contents)
    itemName = contents(i).name;
    % Skip ., .., hidden files/folders, and CSV files
    if strcmp(itemName, '.') || strcmp(itemName, '..') || startsWith(itemName, '.') || endsWith(itemName, '.csv', 'IgnoreCase', true)
        continue;
    end
    itemFullPath = fullfile(currentDir, itemName);
    
    if contents(i).isdir
        % --- Create Standard Subsystem and Add Connection Port ---
        itemCount = itemCount + 1; % Increment counter for positioning this subsystem
        subsystemName = matlab.lang.makeValidName(itemName); 
        
        % Build the path for the new subsystem relative to the current system path
        newSubsystemPath = [currentSystemPath, '/', subsystemName];

        disp(['Creating Subsystem: ', newSubsystemPath]);
        hSubsystem = []; % Initialize handle
        subsystemCreated = false;
        try
            % Add subsystem relative to its parent path (currentSystemPath)
            hSubsystem = add_block('simulink/Ports & Subsystems/Subsystem', newSubsystemPath, 'Position', [xPosSubsystem, yPos + (itemCount-1)*ySpacing, xPosSubsystem+150, yPos + (itemCount-1)*ySpacing+80]); % Slightly wider/taller
            
            % --- Clean up default ports and lines ---
            inBlk = find_system(newSubsystemPath, 'SearchDepth', 1, 'BlockType', 'Inport');
            outBlk = find_system(newSubsystemPath, 'SearchDepth', 1, 'BlockType', 'Outport');
            if ~isempty(inBlk), delete_block(inBlk{1}); end
            if ~isempty(outBlk), delete_block(outBlk{1}); end
            lines = find_system(newSubsystemPath, 'FindAll', 'on', 'Type', 'line');
            if ~isempty(lines), delete_line(lines); end

            % --- Update diagram before adding Simscape port ---
            set_param(bdroot(newSubsystemPath), 'SimulationCommand', 'update'); % Use bdroot to get top model

            % Define internal port path using specified name (e.g., 'Base')
            internalConnPortPath = [newSubsystemPath, '/', connPortName]; 
            hConnPort = add_block(connPortLibPath, internalConnPortPath, 'Position', [xPosConnPort, yPos, xPosConnPort+30, yPos+30]); 
            disp(['  Added internal Connection Port: ', connPortName]);
            subsystemCreated = true;

            % Add entry to subsystemData structure
            newData.Path = newSubsystemPath;
            newData.InternalPortPath = internalConnPortPath;
            newData.SolidBlockPaths = {}; % Initialize empty cell array for solids
            subsystemData(end+1) = newData;

            % Recurse into the directory, passing the NEW subsystem path as the current system path
            subsystemData = createHierarchyAndBlocks(itemFullPath, modelPath, baseRootDir, colorMap, defaultRgbaColor, newSubsystemPath, useAbsolutePaths, connPortName, connPortLibPath, subsystemData); 
            
            try Simulink.BlockDiagram.arrangeSystem(newSubsystemPath); catch; end % Arrange subsystem contents
        catch ME
            % Check for specific 'BlockAlreadyExists' error if run multiple times
             if strcmp(ME.identifier, 'Simulink:Commands:AddBlockAlreadyExists')
                 warning('Subsystem "%s" already exists. Skipping creation, but proceeding into directory.', newSubsystemPath);
                 % Find existing entry in subsystemData to recurse into
                 existingIdx = find(strcmp({subsystemData.Path}, newSubsystemPath), 1);
                 if isempty(existingIdx)
                     % If somehow not in map, add it now (less likely path)
                     newData.Path = newSubsystemPath;
                     newData.InternalPortPath = [newSubsystemPath, '/', connPortName]; % Assume port exists or will be added if needed
                     newData.SolidBlockPaths = {}; 
                     subsystemData(end+1) = newData;
                 end
                 % Still recurse even if subsystem exists
                 subsystemData = createHierarchyAndBlocks(itemFullPath, modelPath, baseRootDir, colorMap, defaultRgbaColor, newSubsystemPath, useAbsolutePaths, connPortName, connPortLibPath, subsystemData); 
             else
                 warning('Could not create subsystem %s or add connection port. Error: %s', newSubsystemPath, ME.message); 
                 if ~isempty(hSubsystem) && ishandle(hSubsystem), try delete_block(hSubsystem); catch; end; end % Clean up subsystem if creation failed mid-way
             end
        end
        
    elseif endsWith(itemName, '.stl', 'IgnoreCase', true)
        % --- Create File Solid Block INSIDE Current Subsystem ---
        
        itemCount = itemCount + 1; % Increment counter for positioning this solid within the current system
        [~, blockNameBase, ~] = fileparts(itemName);
        blockName = matlab.lang.makeValidName(blockNameBase); 
        
        % Block path is relative to the current system path
        blockPath = [currentSystemPath, '/', blockName]; % Path *inside* the current subsystem
        
        disp(['Processing File Solid Block: ', blockPath]); % Display full path
        
        hBlock = []; % Initialize block handle
        blockAddedSuccessfully = false; % Flag to track if add_block worked
        
        try
            % --- Add the block INSIDE the current subsystem ---
            yPosCurrent = yPos + (itemCount - 1) * ySpacing; % Position relative to subsystem origin
            hBlock = add_block('sm_lib/Body Elements/File Solid', blockPath, 'Position', [xPosSolid, yPosCurrent, xPosSolid+100, yPosCurrent+60]);
            
            % *** Check if block was added successfully ***
            if isempty(hBlock) || ~ishandle(hBlock)
                error('Failed to add block %s using add_block.', blockPath); 
            else
                % disp(['  Successfully added block: ', blockPath]); % Suppressed
                blockAddedSuccessfully = true; 
            end

            % --- Calculate Relative Path for CSV ---
            relativePathCSV = erase(itemFullPath, baseRootDir); 
            relativePathCSV = strrep(relativePathCSV, filesep, '/'); 
            relativePathCSV = strip(relativePathCSV, 'left', '/'); 
            
            % --- Get Color & Alpha from Map or Use Default ---
            rgbaColor = defaultRgbaColor; % Assume default [R,G,B,A]
            foundData = false;
            if ~isempty(colorMap) && isKey(colorMap, relativePathCSV)
                mapValue = colorMap(relativePathCSV); % This is [R,G,B,A] or [R,G,B]
                if length(mapValue) == 4, rgbaColor = mapValue; foundData = true; % disp(['  Found RGBA in CSV for "', relativePathCSV, '": [', num2str(rgbaColor), ']']); 
                elseif length(mapValue) == 3, rgbaColor = [mapValue, defaultRgbaColor(4)]; foundData = true; % disp(['  Found RGB in CSV for "', relativePathCSV, '": [', num2str(mapValue), ']. Using default Alpha: ', num2str(defaultRgbaColor(4))]); 
                end
            end
            if ~foundData, warning('Color/Alpha data not found in CSV for: "%s". Using default [%s].', relativePathCSV, num2str(defaultRgbaColor)); end

            % --- Determine File Path to Use ---
            if useAbsolutePaths
                filePathToSet = itemFullPath;
            else
                % Calculate path relative to rootDir
                filePathToSet = erase(itemFullPath, baseRootDir); 
                filePathToSet = strrep(filePathToSet, filesep, '/'); % Use forward slashes
                filePathToSet = strip(filePathToSet, 'left', '/'); 
                % disp(['    - Using relative path: ', filePathToSet]); 
            end

            % --- Configure Block ---
            % disp(['  Setting parameters for: ', blockPath]); 
            set_param(blockPath, 'ExtGeomFileName', filePathToSet); 
            % disp(['    - ExtGeomFileName set to: ', filePathToSet]); 
            set_param(blockPath, 'GraphicType', 'FromGeometry'); 
            % disp('    - GraphicType set to FromGeometry.'); 
            set_param(blockPath, 'UnitType', 'Custom');
            % disp('    - UnitType set to Custom.'); 
            set_param(blockPath, 'BasedOnType', 'Density'); 
            % disp('    - BasedOnType set to Density.'); 
            % *** FIX: Use correct parameter value 'PointMass' ***
            set_param(blockPath, 'InertiaType', 'PointMass');
            % disp('    - InertiaType set to PointMass.');
            set_param(blockPath, 'Mass', '0');
            % disp('    - Mass set to 0.');


            % --- Apply Color ---
            srgbColor = rgbaColor(1:3); srgbColor = max(0.0, min(1.0, srgbColor)); 
            colorString = sprintf('[%f, %f, %f]', srgbColor(1), srgbColor(2), srgbColor(3));
            set_param(blockPath, 'GraphicDiffuseColor', colorString); 
            % disp(['    - Applied color ', colorString, ' to ', blockName]); 

            % --- Apply Opacity ---
            alphaValue = rgbaColor(4); alphaValue = max(0.0, min(1.0, alphaValue)); 
            opacityString = sprintf('%f', alphaValue); 
            set_param(blockPath, 'GraphicOpacity', opacityString); 
            % disp(['    - Applied opacity ', opacityString, ' to ', blockName]); 
            
            % --- Store solid block path in subsystemData ---
            foundSubsystem = false;
            for k=1:length(subsystemData)
                if strcmp(subsystemData(k).Path, currentSystemPath)
                    subsystemData(k).SolidBlockPaths{end+1} = blockPath;
                    foundSubsystem = true;
                    break;
                end
            end
            if ~foundSubsystem && ~strcmp(currentSystemPath, modelPath) % Don't warn if solids are directly in root model
                 warning('Could not find entry for subsystem "%s" in subsystemData map to store solid "%s".', currentSystemPath, blockName);
            end

        catch ME
            % Provide more context in the error message
            if blockAddedSuccessfully
                 % Error likely occurred during set_param
                 warning('Could not configure File Solid block %s after adding it. Error: %s', blockPath, ME.message);
            else
                 % Error likely occurred during add_block itself
                 warning('Could not add or configure File Solid block %s. Error: %s', blockPath, ME.message);
            end
             
            % Display file/path info for debugging
            disp(['  File Path: ', itemFullPath]);
            if exist('relativePathCSV','var'), disp(['  Relative Path Used for CSV: ', relativePathCSV]); end
             
             % Restore cleanup behavior: Delete block on error
             if ~isempty(hBlock) && ishandle(hBlock), try delete_block(hBlock); catch; end; end 
        end
    end
end
end

% --- Helper Function: PASS 2 - Connect Blocks ---
function connectInternalsRecursive(currentSystemPath, connPortName)
% Recursively connects:
% 1. File Solid blocks to the internal Connection Port ('Base') within the current subsystem.
% 2. The internal Connection Port ('Base') of the current subsystem to the 
%    external port ('LConn') of any child subsystems within it.

internalConnPortPath = [currentSystemPath, '/', connPortName];
internalConnPortHandle = []; % Initialize

% Find the internal connection port handle for the current system
try
    internalConnPorts = get_param(internalConnPortPath, 'PortHandles');
    expectedInternalConnPortName = 'RConn'; % Assume name for Conn Port's single port
    if ~isfield(internalConnPorts, expectedInternalConnPortName)
        expectedInternalConnPortName = 'Port'; % Try alternative
        if ~isfield(internalConnPorts, expectedInternalConnPortName)
             warning('Could not find expected port handle ("RConn" or "Port") for internal Connection Port %s. Skipping connections originating from this port.', internalConnPortPath);
        else
             internalConnPortHandle = internalConnPorts.(expectedInternalConnPortName);
        end
    else
         internalConnPortHandle = internalConnPorts.(expectedInternalConnPortName);
    end
catch ME_find_conn
    warning('Could not find internal connection port "%s" in subsystem "%s". Skipping connections within/from this subsystem. Error: %s', connPortName, currentSystemPath, ME_find_conn.message);
    % Cannot proceed with connections if the internal port is missing
    return; 
end

% --- 1. Connect Solids to this Subsystem's Internal Port ---
if ~isempty(internalConnPortHandle) && ishandle(internalConnPortHandle)
    solidBlocks = find_system(currentSystemPath, 'SearchDepth', 1, 'ReferenceBlock', 'sm_lib/Body Elements/File Solid');
    if ~isempty(solidBlocks)
        disp(['Connecting solids in: ', currentSystemPath]);
        for k = 1:length(solidBlocks)
            blockPath = solidBlocks{k};
            blockName = get_param(blockPath, 'Name');
            try
                solidPorts = get_param(blockPath, 'PortHandles');
                expectedSolidRefPortName = 'RConn'; 
                if ~isfield(solidPorts, expectedSolidRefPortName)
                     warning('Could not find expected Reference port handle ("%s") for File Solid block %s. Skipping connection.', expectedSolidRefPortName, blockPath);
                     continue; 
                end
                solidReferencePort = solidPorts.(expectedSolidRefPortName); 

                % Connect Solid 'R' port to internal Connection Port 'R' port
                disp(['  Connecting ', blockName, '/R to internal port ', connPortName, '/', expectedInternalConnPortName]);
                add_line(currentSystemPath, solidReferencePort, internalConnPortHandle, 'autorouting', 'on'); 
            catch ME_conn_solid
                warning('Could not connect solid block %s to internal port. Error: %s', blockPath, ME_conn_solid.message);
            end
        end
    end
else
     disp(['Skipping solid connections in ', currentSystemPath, ' as internal port handle is invalid or missing.']);
end


% --- 2. Connect this Subsystem's Internal Port to Child Subsystems ---
% Find child subsystems directly within the current system
childSubSystems = find_system(currentSystemPath, 'SearchDepth', 1, 'BlockType', 'SubSystem');
childSubSystems = setdiff(childSubSystems, currentSystemPath); % Exclude self

if ~isempty(childSubSystems) && ~isempty(internalConnPortHandle) && ishandle(internalConnPortHandle) % Check if internal port handle is valid
    disp(['Connecting internal port of ', currentSystemPath, ' to child subsystems...']);
    for k = 1:length(childSubSystems)
        childSubsystemPath = childSubSystems{k};
        childSubsystemName = get_param(childSubsystemPath,'Name');
        try
            childSubsystemPorts = get_param(childSubsystemPath, 'PortHandles');
            externalChildPortName = 'LConn'; % Assume external port is LConn
            
            if isfield(childSubsystemPorts, externalChildPortName) && ~isempty(childSubsystemPorts.(externalChildPortName))
                 if isscalar(childSubsystemPorts.(externalChildPortName))
                    externalChildPortHandle = childSubsystemPorts.(externalChildPortName);
                 else
                    externalChildPortHandle = childSubsystemPorts.(externalChildPortName)(1); 
                 end
                 
                 % Check if child external port handle is valid
                 if ~isempty(externalChildPortHandle) && ishandle(externalChildPortHandle)
                     disp(['  Connecting ', connPortName, '/', expectedInternalConnPortName, ' to external port ', externalChildPortName, ' of ', childSubsystemName]);
                     % Connection happens within the current system path (parent of child)
                     add_line(currentSystemPath, internalConnPortHandle, externalChildPortHandle, 'autorouting', 'on');
                 else
                     warning('External port handle "%s" for child subsystem %s is invalid. Skipping connection.', externalChildPortName, childSubsystemPath);
                 end
             else
                  warning('Could not find expected external port handle field "%s" on child subsystem %s. Skipping connection from parent.', externalChildPortName, childSubsystemPath);
             end
        catch ME_conn_child_sub
            warning('Error connecting internal port of %s to child subsystem %s. Error: %s', currentSystemPath, childSubsystemPath, ME_conn_child_sub.message);
        end
    end
end

% --- 3. Recurse into Child Subsystems ---
for k = 1:length(childSubSystems)
    connectInternalsRecursive(childSubSystems{k}, connPortName);
end

end
