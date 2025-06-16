% --- Script to Uncomment All Blocks in a Simulink Model ---

% 1. Specify the name of your Simulink model (without .slx)
modelName = 'SUV_colored'; % <--- CHANGE THIS

% 2. Make sure the model is loaded
if ~bdIsLoaded(modelName)
    load_system(modelName);
    disp(['Model loaded: ', modelName]);
end
% Optional: Open the model editor to see changes visually
% open_system(modelName);

% 3. Find all blocks that are commented 'on' or 'through'
%    'LookUnderMasks', 'all': Searches inside subsystems
%    'FollowLinks', 'on': Searches inside library links
commentedBlocks = find_system(modelName, ...
                              'LookUnderMasks', 'all' ...
                               );

commentedThroughBlocks = find_system(modelName, ...
                                     'LookUnderMasks', 'all', ...
                                     'FollowLinks', 'on', ...
                                     'Commented', 'through');

% Combine the lists
allCommentedBlocks = [commentedBlocks; commentedThroughBlocks];
allCommentedBlocks = unique(allCommentedBlocks); % Remove duplicates if any

% 4. Loop through the found blocks and uncomment them
if isempty(allCommentedBlocks)
    disp(['No commented blocks found in ', modelName, '.']);
else
    disp(['Found ', num2str(length(allCommentedBlocks)), ' commented block(s). Uncommenting...']);
    for i = 1:length(allCommentedBlocks)
        blockPath = allCommentedBlocks{i};
        try
            % Check again before setting, just in case
            currentStatus = get_param(blockPath, 'Commented');
            if ~strcmp(currentStatus, 'off')
                 disp(['Uncommenting: ', blockPath]);
                 set_param(blockPath, 'Commented', 'off');
            end
        catch ME
             % Warn if a block couldn't be uncommented (e.g., in a locked library)
            warning('Could not uncomment block ''%s'': %s', blockPath, ME.message);
        end
    end
    disp('Finished uncommenting.');

    % 5. Save the changes to the model
    disp(['Saving model: ', modelName]);
    save_system(modelName);
    disp('Model saved.');
end

% Optional: Close the model if you opened it
% close_system(modelName);

disp('--- Script finished ---');