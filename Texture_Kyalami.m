%% --- Script to Map a Geo-Referenced Image to a 3D Surface with Upsampling ---

% --- 0. User-Defined Parameters ---
% Choose how you want to define the control points for texture mapping.
% Options: 'FourCorners' or 'TraceBased'
controlPointMethod = 'TraceBased'; % <<< CHANGE THIS to 'TraceBased' if you have trace data

% UPSAMPLE FACTOR for terrain data resolution
% 1 = no upsampling, 2 = double resolution in each X/Y dimension, etc.
% Higher values increase computation time and memory.
upsampleFactor = 10; % Example: double the resolution

% --- 1. Define Surface Geometry and Geographic Coordinates ---
fprintf('--- Section 1: Loading and Preparing Surface Data ---\n');

% OPTION A: USING YOUR KYALAMI DATA (Recommended for your case)
fprintf('Attempting to load and prepare Kyalami terrain data...\n');
% Ensure your 'Terrain' structure is loaded into the workspace before running this script.
% For example, uncomment and use:
% load('Your_Kyalami_Data_File.mat'); % This .mat file should contain the 'Terrain' structure.

% Original (potentially coarse) X and Y coordinate vectors
x_coords_vec_orig = Terrain.local.x_b.Data; 
y_coords_vec_orig = Terrain.local.y_b.Data; 

% Create original 2D grid matrices for interpolation reference
[X_local_orig, Y_local_orig] = meshgrid(x_coords_vec_orig, y_coords_vec_orig);
fprintf('Original X_local_orig and Y_local_orig created from meshgrid. Dimensions: %s\n', mat2str(size(X_local_orig)));

% Prepare original Z_local_orig, Lat_grid_orig, Lon_grid_orig
Z_local_raw = Terrain.local.Grid_surface.Data;
if isequal(size(Z_local_raw'), size(X_local_orig)) 
    Z_local_orig = Z_local_raw'; 
    fprintf('Z_local_orig assigned and transposed. Dimensions: %s\n', mat2str(size(Z_local_orig)));
elseif isequal(size(Z_local_raw), size(X_local_orig))
    Z_local_orig = Z_local_raw;
    fprintf('Z_local_orig assigned (no transpose needed). Dimensions: %s\n', mat2str(size(Z_local_orig)));
else
    error('Z_local_raw dimensions (%s) do not match X_local_orig (%s) even after considering transpose. Cannot proceed with interpolation.', mat2str(size(Z_local_raw)), mat2str(size(X_local_orig)));
end

Lat_grid_raw = Terrain.lat_lon_ele.latitude_grid.Data;
Lon_grid_raw = Terrain.lat_lon_ele.longitude_grid.Data;
expected_rows_orig = numel(y_coords_vec_orig); 
expected_cols_orig = numel(x_coords_vec_orig); 

if isvector(Lat_grid_raw) && numel(Lat_grid_raw) == (expected_rows_orig * expected_cols_orig)
    Lat_grid_orig = reshape(Lat_grid_raw, expected_rows_orig, expected_cols_orig);
elseif ismatrix(Lat_grid_raw) && isequal(size(Lat_grid_raw), [expected_rows_orig, expected_cols_orig])
    Lat_grid_orig = Lat_grid_raw;
elseif ismatrix(Lat_grid_raw) && isequal(size(Lat_grid_raw'), [expected_rows_orig, expected_cols_orig])
    Lat_grid_orig = Lat_grid_raw';
else
    error('Lat_grid_raw (size %s) cannot be conformed to original grid size %dx%d.', mat2str(size(Lat_grid_raw)), expected_rows_orig, expected_cols_orig);
end

if isvector(Lon_grid_raw) && numel(Lon_grid_raw) == (expected_rows_orig * expected_cols_orig)
    Lon_grid_orig = reshape(Lon_grid_raw, expected_rows_orig, expected_cols_orig);
elseif ismatrix(Lon_grid_raw) && isequal(size(Lon_grid_raw), [expected_rows_orig, expected_cols_orig])
    Lon_grid_orig = Lon_grid_raw;
elseif ismatrix(Lon_grid_raw) && isequal(size(Lon_grid_raw'), [expected_rows_orig, expected_cols_orig])
    Lon_grid_orig = Lon_grid_raw';
else
     error('Lon_grid_raw (size %s) cannot be conformed to original grid size %dx%d.', mat2str(size(Lon_grid_raw)), expected_rows_orig, expected_cols_orig);
end
fprintf('Original Z_local_orig, Lat_grid_orig, and Lon_grid_orig prepared.\n');

% --- Upsampling Step ---
if upsampleFactor > 1 && upsampleFactor == round(upsampleFactor)
    fprintf('Upsampling terrain data by a factor of %d...\n', upsampleFactor);
    % Create finer coordinate vectors
    num_fine_x_points = (numel(x_coords_vec_orig) - 1) * upsampleFactor + 1;
    num_fine_y_points = (numel(y_coords_vec_orig) - 1) * upsampleFactor + 1;
    
    x_coords_vec_fine = linspace(min(x_coords_vec_orig), max(x_coords_vec_orig), num_fine_x_points);
    y_coords_vec_fine = linspace(min(y_coords_vec_orig), max(y_coords_vec_orig), num_fine_y_points);
    
    [X_local_fine, Y_local_fine] = meshgrid(x_coords_vec_fine, y_coords_vec_fine);
    fprintf('Fine X_local_fine and Y_local_fine created. Dimensions: %s\n', mat2str(size(X_local_fine)));
    
    % Interpolate Z, Lat, Lon onto the finer grid
    % Using 'makima' for potentially smoother results, 'linear' is faster.
    interpolation_method = 'linear'; % Can also be 'cubic', 'spline', 'makima'
    
    fprintf('Interpolating Z_local_orig...\n');
    Z_local = interp2(X_local_orig, Y_local_orig, Z_local_orig, X_local_fine, Y_local_fine, interpolation_method);
    fprintf('Interpolating Lat_grid_orig...\n');
    Lat_grid = interp2(X_local_orig, Y_local_orig, Lat_grid_orig, X_local_fine, Y_local_fine, interpolation_method);
    fprintf('Interpolating Lon_grid_orig...\n');
    Lon_grid = interp2(X_local_orig, Y_local_orig, Lon_grid_orig, X_local_fine, Y_local_fine, interpolation_method);
    
    X_local = X_local_fine; % Use the fine grid for plotting
    Y_local = Y_local_fine; % Use the fine grid for plotting
    
    fprintf('Upsampling complete. Using finer grids for plotting.\n');
else
    fprintf('No upsampling performed (upsampleFactor = %g).\n', upsampleFactor);
    X_local = X_local_orig;
    Y_local = Y_local_orig;
    Z_local = Z_local_orig;
    Lat_grid = Lat_grid_orig;
    Lon_grid = Lon_grid_orig;
end
% --- END OF OPTION A & UPSAMPLING ---


% --- VALIDATION STEP: Ensure all key grid dimensions match ---
if ~(isequal(size(X_local), size(Y_local)) && isequal(size(X_local), size(Z_local)) && ...
     isequal(size(X_local), size(Lat_grid)) && isequal(size(X_local), size(Lon_grid)))
    fprintf(2, 'Dimension Mismatch Error After Preparation/Upsampling:\n');
    fprintf(2, '  Size X_local: %s, Y_local: %s, Z_local: %s, Lat_grid: %s, Lon_grid: %s\n', ...
        mat2str(size(X_local)), mat2str(size(Y_local)), mat2str(size(Z_local)), mat2str(size(Lat_grid)), mat2str(size(Lon_grid)));
    error('Dimension mismatch: All grid matrices (X_local, Y_local, Z_local, Lat_grid, Lon_grid) must have the same dimensions.');
end
fprintf('Final grid dimensions validated successfully: %s\n', mat2str(size(X_local)));
[numRowsSurface, numColsSurface] = size(X_local);

% --- 2. Load Google Earth Image ---
fprintf('\n--- Section 2: Loading Texture Image ---\n');
googleEarthImageFile = 'Data\Kyalami_T.png'; 
try
    googleEarthImage_orig = imread(googleEarthImageFile);
    fprintf('Google Earth image "%s" loaded. Original Dimensions: %s\n', ...
            googleEarthImageFile, mat2str(size(googleEarthImage_orig)));
    
      googleEarthImage = rot90(googleEarthImage_orig, 2); 
     % googleEarthImage = permute(googleEarthImage_orig, [2 1 3]);
     googleEarthImage = fliplr(googleEarthImage);
    fprintf('Applied rot90(...,3) to the image.\n');
catch ME
    warning('Could not load/process Google Earth image: %s. Error: %s. Using fallback.', googleEarthImageFile, ME.message);
    googleEarthImage = uint8(cat(3, repmat(uint8(linspace(0,255,numColsSurface)),numRowsSurface,1), ...
                                   repmat(uint8(linspace(0,255,numRowsSurface))',1,numColsSurface), ...
                                   ones(numRowsSurface,numColsSurface)*128));
end

[imageHeight, imageWidth, imageChannels] = size(googleEarthImage);
fprintf('Final image dimensions after manipulation (Height x Width x Channels): %d x %d x %d\n', imageHeight, imageWidth, imageChannels);
if imageChannels ~= 3 && imageChannels == 1 
    googleEarthImage = cat(3, googleEarthImage, googleEarthImage, googleEarthImage); 
    fprintf('Converted grayscale texture image to RGB.\n');
    [~, ~, imageChannels] = size(googleEarthImage); % Update channel count
elseif imageChannels > 3 
    googleEarthImage = googleEarthImage(:,:,1:3); 
    fprintf('Took RGB channels from multi-channel image.\n');
    [~, ~, imageChannels] = size(googleEarthImage); % Update channel count
elseif imageChannels ~=3 
    error('Texture image does not have 1 (grayscale), 3 (RGB), or 4 (RGBA) channels. Cannot process.');
end


% --- 3. Define Control Points for Transformation ---
fprintf('\n--- Section 3: Defining Control Points for Transformation ---\n');
movingPoints_geo = []; 
fixedPoints_pixels = []; 

if strcmpi(controlPointMethod, 'FourCorners')
    fprintf('Using FourCorners method for control points.\n');
    imageCornerLats_geo = [-26.00390, -26.00393, -25.99063, -25.99063];
    imageCornerLons_geo = [28.05603,  28.07923,  28.07986,  28.05542];
    movingPoints_geo = [imageCornerLons_geo(1), imageCornerLats_geo(1); ... 
                        imageCornerLons_geo(2), imageCornerLats_geo(2); ...
                        imageCornerLons_geo(3), imageCornerLats_geo(3); ...
                        imageCornerLons_geo(4), imageCornerLats_geo(4)];
    fixedPoints_pixels = [1, imageHeight;         
                          1, 1;                  
                          imageWidth, 1;         
                          imageWidth, imageHeight];
    fprintf('  Defined 4 corner points. Ensure fixedPoints_pixels correctly map to geographic corners AFTER image rotation.\n');

elseif strcmpi(controlPointMethod, 'TraceBased')
    fprintf('Using TraceBased method for control points.\n');
    % Trace 1 (e.g., left edge of the track)
    trace1_geo_lon = [28.069969, 28.065989, 28.060233, 28.065754]; % Example Longitudes
    trace1_geo_lat = [-25.998798, -25.995129, -26.000057, -25.996381]; % Example Latitudes
    % MANUALLY IDENTIFY THESE PIXEL COORDINATES IN THE ROTATED `googleEarthImage`
    trace1_pixels_y = [2006,  3404,  1507,  2926];  % Example X pixels (columns)
    trace1_pixels_x = [4902,  3503, 1515, 3449]; % Example Y pixels (rows)

    % Trace 2 (e.g., right edge of the track)
    trace2_geo_lon = [28.069869, 28.065979, 28.060334, 28.065762]; % Example Longitudes
    trace2_geo_lat = [-25.99871, -25.995214, -26.000054, -25.996229]; % Example Latitudes
    % MANUALLY IDENTIFY THESE PIXEL COORDINATES
    trace2_pixels_y = [2039, 3367, 1510, 2986]; % Example X pixels
    trace2_pixels_x = [4865, 3507, 1564, 3447]; % Example Y pixels
    if ~exist('trace1_geo_lon', 'var') || isempty(trace1_geo_lon)
        error('TraceBased method selected, but trace data (e.g., trace1_geo_lon) is missing or empty. Please define it.');
    else
        movingPoints_geo = [trace1_geo_lon(:), trace1_geo_lat(:); trace2_geo_lon(:), trace2_geo_lat(:)];
        fixedPoints_pixels = [trace1_pixels_x(:), trace1_pixels_y(:); trace2_pixels_x(:), trace2_pixels_y(:)];
        fprintf('  Defined %d points from traces.\n', size(movingPoints_geo,1));
    end
else
    error('Invalid controlPointMethod specified. Choose "FourCorners" or "TraceBased".');
end

tformType = 'projective'; 
if size(movingPoints_geo,1) < 4
    if strcmpi(tformType, 'projective')
        warning('Fewer than 4 control points (%d provided). "projective" transform may be unstable or fail. Consider adding more points or using "affine".', size(movingPoints_geo,1));
        if size(movingPoints_geo,1) <3
            error('At least 3 control points are required for "affine" transformation.');
        end
        tformType = 'affine'; 
        fprintf('Switching to "affine" transformation due to insufficient points for "projective".\n');
    end
elseif size(movingPoints_geo,1) < 3 
     error('At least 3 control points are required for "affine" transformation.');
end


% --- 4. Create Transformation and Map Texture ---
fprintf('\n--- Section 4: Creating Transformation and Mapping Texture ---\n');
try
    tform = fitgeotrans(movingPoints_geo, fixedPoints_pixels, tformType);
    fprintf('%s transformation fitted successfully.\n', tformType);
catch ME_tform
    warning('Could not fit %s transformation: %s', tformType, ME_tform.message);
    warning('Falling back to simple min/max normalization (may be inaccurate).');
    imageLatMin_fallback = min(movingPoints_geo(:,2)); imageLatMax_fallback = max(movingPoints_geo(:,2));
    imageLonMin_fallback = min(movingPoints_geo(:,1)); imageLonMax_fallback = max(movingPoints_geo(:,1));
    tform = []; 
end

surfaceCData = zeros(numRowsSurface, numColsSurface, imageChannels, 'like', googleEarthImage);
fprintf('Mapping geographic coordinates to texture using transformation...\n');
surfacePoints_geo_for_transform = [Lon_grid(:), Lat_grid(:)]; 

if ~isempty(tform)
    transformedPoints_pixels = transformPointsForward(tform, surfacePoints_geo_for_transform);
else 
    fprintf('Using fallback min/max normalization for texture mapping.\n');
    norm_lon = (surfacePoints_geo_for_transform(:,1) - imageLonMin_fallback) / (imageLonMax_fallback - imageLonMin_fallback + eps); 
    norm_lat = (surfacePoints_geo_for_transform(:,2) - imageLatMin_fallback) / (imageLatMax_fallback - imageLatMin_fallback + eps);
    norm_lon = max(0, min(1, norm_lon));
    norm_lat = max(0, min(1, norm_lat));
    pixel_x = 1 + norm_lon * (imageWidth - 1);
    pixel_y = 1 + (1 - norm_lat) * (imageHeight - 1); 
    transformedPoints_pixels = [pixel_x, pixel_y];
end

if numel(transformedPoints_pixels(:,1)) ~= (numRowsSurface * numColsSurface)
    error('CRITICAL ERROR: Number of transformed pixel points (%d) does not match expected surface grid size (%d) BEFORE reshape.', numel(transformedPoints_pixels(:,1)), (numRowsSurface * numColsSurface));
end

pixel_cols_grid = reshape(transformedPoints_pixels(:,1), numRowsSurface, numColsSurface);
pixel_rows_grid = reshape(transformedPoints_pixels(:,2), numRowsSurface, numColsSurface);

% --- DIAGNOSTICS ---
fprintf('\n--- DIAGNOSTICS for Texture Mapping ---\n');
fprintf('Min/Max calculated pixel columns (before rounding): [%.2f, %.2f]\n', min(pixel_cols_grid(:)), max(pixel_cols_grid(:)));
fprintf('Min/Max calculated pixel rows (before rounding):    [%.2f, %.2f]\n', min(pixel_rows_grid(:)), max(pixel_rows_grid(:)));
fprintf('Image dimensions (Width x Height): [%d x %d]\n', imageWidth, imageHeight);
figure('Name', 'Diagnostic: Geographic Coverage & Control Points');
plot(movingPoints_geo(:,1), movingPoints_geo(:,2), 'ro-', 'MarkerFaceColor', 'r', 'DisplayName', 'Control Points (Geo)');
hold on;
scatter(Lon_grid(:), Lat_grid(:), 5, 'b', 'filled', 'DisplayName', 'Surface Grid Points (Lat/Lon)');
hold off; xlabel('Longitude'); ylabel('Latitude'); title('Geographic Coverage & Control Points');
legend show; grid on; axis equal;
figure('Name', 'Diagnostic: Calculated Pixel Indices');
subplot(1,2,1); imagesc(pixel_cols_grid); axis equal tight; colorbar; title('Calculated Column Indices');
subplot(1,2,2); imagesc(pixel_rows_grid); axis equal tight; colorbar; title('Calculated Row Indices');
sgtitle('Pixel Indices Mapped to Surface Grid');
% --- END OF DIAGNOSTICS ---

for r = 1:numRowsSurface
    for c = 1:numColsSurface
        col_idx = round(pixel_cols_grid(r,c));
        row_idx = round(pixel_rows_grid(r,c));
        col_idx = max(1, min(imageWidth, col_idx));
        row_idx = max(1, min(imageHeight, row_idx));
        surfaceCData(r, c, :) = googleEarthImage(row_idx, col_idx, :);
    end
end
fprintf('Texture CData generated for the surface.\n');

% --- 5. Create the Textured Surface Plot ---
fprintf('\n--- Section 5: Creating Surface Plot ---\n');
figHandle = figure('Name', 'Geo-Referenced Textured Surface (Control Points)', 'NumberTitle', 'off');
ax = axes('Parent', figHandle); 
set(figHandle, 'GraphicsSmoothing', 'on');
hSurface = surf(ax, X_local, Y_local, Z_local, surfaceCData, ...
                'FaceColor', 'texturemap', 'EdgeColor', 'none', ...
                'DisplayName', 'Geo-Textured Surface');
fprintf('Surface plotted.\n');
shading(ax, 'interp'); 
fprintf('Texture shading set to "interp".\n');

% --- 6. Adjust Plot Appearance ---
fprintf('\n--- Section 6: Adjusting Plot Appearance ---\n');
title(ax, 'Surface with Google Earth Image (Mapped by Control Points)');
xlabel(ax, 'Local X'); ylabel(ax, 'Local Y'); zlabel(ax, 'Local Z');
axis(ax, 'tight'); grid(ax, 'on');
lighting(ax, 'gouraud'); camlight(ax, 'headlight'); material(hSurface, 'dull'); 
hold on
plot3(flipud(Track.local.x_c.Data),flipud(Track.local.y_c.Data),Track.local.z_c.Data' + 0.1, 'r', 'LineWidth', 2) 
view(ax, -30, 25); rotate3d(ax, 'on'); 
disp('Script finished.');
