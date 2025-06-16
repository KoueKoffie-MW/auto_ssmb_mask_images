function isValid = validateGeometry(vertices, faces)
% Performs basic checks on vertex and face data.

    isValid = false; % Default to false
    if isempty(vertices) || isempty(faces)
        fprintf('  ERROR: Geometry validation failed (empty vertices or faces).\n');
        return;
    end
    if ~isnumeric(faces) || ~ismatrix(faces) || size(faces,2)~=3
         fprintf('  ERROR: Geometry validation failed (faces not numeric Mx3 matrix).\n');
         return;
    end
     if ~isnumeric(vertices) || ~ismatrix(vertices) || size(vertices,2)~=3
          fprintf('  ERROR: Geometry validation failed (vertices not numeric Nx3 matrix).\n');
          return;
     end
     % Check if faces contains non-integer values
     if any(mod(faces(:), 1) ~= 0)
         fprintf('  ERROR: Geometry validation failed (face indices not integers).\n');
         return;
     end
     % Check for indices less than 1
     if any(faces(:) < 1)
          fprintf('  ERROR: Geometry validation failed (face indices < 1).\n');
          return;
     end
     % Check for indices greater than the number of vertices
     numVertices = size(vertices, 1);
      if any(faces(:) > numVertices)
           fprintf('  ERROR: Geometry validation failed (face index > number of vertices).\n');
           return;
      end

    isValid = true; % All checks passed
    fprintf('  Geometry data validated successfully.\n');

end % END FUNCTION validateGeometry
