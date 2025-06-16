function simpleSubsystemConnectionTest()
% Creates a new Simscape Multibody model using smnew.
% Adds one standard subsystem named 'TestSub'.
% Cleans the default Inport/Outport blocks and lines from the subsystem.
% Updates the diagram.
% Adds a Simscape Connection Port named 'Base' inside 'TestSub'.
% Tries to connect the World Frame 'F' port to the external port of 'TestSub' 
% using port HANDLES identified via get_param.

modelName = 'sm_simple_test_model';
subsystemName = 'TestSub';
connPortName = 'Base'; % Name for the internal connection port
connPortLibPath = 'nesl_utility/Connection Port'; % Library path

fprintf('Starting simple subsystem test...\n');

% --- Ensure necessary libraries are loaded ---
if ~bdIsLoaded('sm_lib'), try load_system('sm_lib'); catch ME, error('Simscape Multibody (sm_lib) could not be loaded. Error: %s', ME.message); end; end
if ~bdIsLoaded('nesl_utility'), try load_system('nesl_utility'); catch ME, error('Simscape Utilities (nesl_utility) could not be loaded. Error: %s', ME.message); end; end 

% --- Create Model ---
if bdIsLoaded(modelName), close_system(modelName, 0); end % Close if already open
try
    smnew(modelName); 
    open_system(modelName);
    modelPath = getfullname(bdroot); % Get the full path of the created model
    fprintf('Model created: %s\n', modelPath);
catch ME_smnew
     error('Failed to create model using smnew(''%s''). Error: %s', modelName, ME_smnew.message);
end

% --- Find World Frame ---
hWorldFrame = [];
try
    hWorldFrame = find_system(modelPath, 'SearchDepth', 1, 'LookUnderMasks', 'on', 'FollowLinks', 'on', 'ReferenceBlock', 'sm_lib/Frames and Transforms/World Frame');
    if isempty(hWorldFrame)
        error('Could not find the "World Frame" block created by smnew.');
    end
    hWorldFrame = hWorldFrame{1}; 
    fprintf('Found World Frame: %s\n', hWorldFrame);
catch ME_findWF
    close_system(modelName, 0);
    error('Failed to find World Frame. Error: %s', ME_findWF.message);
end

% --- Create Subsystem, Clean, Add Port ---
newSubsystemPath = [modelPath, '/', subsystemName];
hSubsystem = [];
internalConnPortPath = ''; % Initialize
try
    fprintf('Creating Subsystem: %s\n', newSubsystemPath);
    hSubsystem = add_block('simulink/Ports & Subsystems/Subsystem', newSubsystemPath, 'Position', [200, 50, 350, 150]);
            
    % Clean up default ports and lines
    fprintf('  Cleaning default ports/lines...\n');
    inBlk = find_system(newSubsystemPath, 'SearchDepth', 1, 'BlockType', 'Inport');
    outBlk = find_system(newSubsystemPath, 'SearchDepth', 1, 'BlockType', 'Outport');
    if ~isempty(inBlk), delete_block(inBlk{1}); end
    if ~isempty(outBlk), delete_block(outBlk{1}); end
    lines = find_system(newSubsystemPath, 'FindAll', 'on', 'Type', 'line');
    if ~isempty(lines), delete_line(lines); end
    fprintf('  Default ports/lines cleaned.\n');

    % Update diagram before adding Simscape port
    fprintf('  Updating diagram...\n');
    set_param(modelPath, 'SimulationCommand', 'update'); 
    fprintf('  Diagram updated.\n');

    % Add Connection Port
    internalConnPortPath = [newSubsystemPath, '/', connPortName]; 
    hConnPort = add_block(connPortLibPath, internalConnPortPath, 'Position', [30, 60, 60, 90]); % Remove PortLocation
    fprintf('  Added internal Connection Port: %s\n', connPortName);

catch ME_subsys
    close_system(modelName, 0);
    error('Failed during subsystem creation or port addition. Error: %s', ME_subsys.message);
end

% --- Connect World Frame to Subsystem ---
try
    fprintf('Connecting World Frame to Subsystem using port handles...\n');
    worldFramePorts = get_param(hWorldFrame, 'PortHandles');
    subsystemPorts = get_param(hSubsystem, 'PortHandles'); % Get handles AFTER adding port
    
    % Use the port handle field names confirmed via get_param
    worldFollowerPortName = 'RConn'; % World Frame 'F' port handle field name
    externalPortName = 'LConn';    % Subsystem external port handle field name (corresponding to internal 'Base')
    
    if ~isfield(worldFramePorts, worldFollowerPortName)
         error('Could not find World Frame port handle field "%s".', worldFollowerPortName);
    end
     if ~isfield(subsystemPorts, externalPortName)
          warning('Could not find expected external port handle field "%s" on subsystem %s. Check port handles.', externalPortName, newSubsystemPath);
          disp('Available subsystem ports:');
          disp(subsystemPorts); 
          error('Cannot connect World Frame to subsystem.'); % Stop if port not found
     end

    worldFollowerPortHandle = worldFramePorts.(worldFollowerPortName); 
    externalSubsystemPortHandle = subsystemPorts.(externalPortName);

    % Check if handles are valid before connecting
    if isempty(worldFollowerPortHandle) || ~ishandle(worldFollowerPortHandle)
        error('World Frame port handle is invalid.');
    end
     if isempty(externalSubsystemPortHandle) || ~ishandle(externalSubsystemPortHandle)
        error('Subsystem external port handle is invalid.');
    end

    % Connection happens at the top level (modelPath)
    add_line(modelPath, worldFollowerPortHandle, externalSubsystemPortHandle, 'autorouting', 'on');
    fprintf('Connected World Frame to Subsystem external port %s.\n', externalPortName);

catch ME_connect
    close_system(modelName, 0);
    error('Failed during World Frame to Subsystem connection using port handles. Error: %s', ME_connect.message);
end

% --- Final Steps ---
try 
    Simulink.BlockDiagram.arrangeSystem(modelPath); 
catch ME_arrange
    warning('Could not auto-arrange model. Error: %s', ME_arrange.message);
end
save_system(modelName);
fprintf('Script finished successfully. Model saved as: %s.slx\n', modelName);

end
