function [Vq] = interp_custom(X, V, Xq)
    %It interpolates the function X and V through a piece-wise linearization.
    %X and V are a N double vectors. The algorithm selects the range where Xi < Xq < Xi+1, then calculates the specific cost Vq = Vi + (Vi+1 - Vi) * (Xq - Xi) / (Xi+1 - Xi).
    %When Xq<Xi, Vq = Nan; when Xq>Xend, Vq = Nan
    X = X(:);
    V = V(:);
    Xq = Xq(:);
    
    %Variables are sorted by the X to simplify the calculations
    %[X_sorted, id] = sort(X(:), 'ascend');
    V_sorted = V(:);%V(id);
    X_sorted = X(:);
    %V_sorted = V_sorted(:);
    
    Vq = zeros(size(Xq, 1), 1);
    
    for r = 1:size(Xq, 1)
        
        if Xq(r) < X_sorted(1)
            %Xq < Xi
            Vq(r) = nan;
        elseif Xq(r) > X_sorted(end)
            %Xq > Xend
            Vq(r) = nan;
        else
            %Xi-1 < Xq < Xi
            %The following loop identify the index i (last_id) corresponding to the block
            index = 1;
            for i = 2:max(size(X_sorted))
                if Xq(r) <= X_sorted(i)
                    index = i;
                    break;
                end
            end
            
            Vq(r) = V_sorted(index - 1) + (V_sorted(index) - V_sorted(index - 1)) * (Xq(r) - X_sorted(index - 1))/(X_sorted(index) - X_sorted(index - 1));
        end
    end
end