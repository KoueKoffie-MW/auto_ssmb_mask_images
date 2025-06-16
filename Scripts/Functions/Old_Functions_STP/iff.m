function out = iff(condition, trueVal, falseVal)
% Simple inline if function (ternary operator equivalent).
% Returns trueVal if condition is true, otherwise returns falseVal.
    if condition
        out = trueVal;
    else
        out = falseVal;
    end
end