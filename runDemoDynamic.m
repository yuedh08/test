% RUNDEMODYNAMIC: 1D 热-弹-动 + 应力波厚度方向分布 完整版本 (2025-10-01)
% -----------------------------------------------------------------------------
% 功能概述:
%   多脉冲 X 射线脉冲沉积 -> 1D / 轴对称显式导热 + 脉冲累积烧蚀 + 动量估算
%   + (准静态热应力 或 1D 动力热弹性波)。
%   当前文件设置为主函数 runDemoDynamic (文件名与首函数一致，可直接调用)。
%
% 新增/改进要点:
%   1. 动力热弹性波历史应力 σ(z,t) 汇总 (results.mechanics.wave.sigmaMatrix)
%   2. 可视化函数 plotStressWaveMap()
%   3. 修复 1D 模式下 quasi-static 应力计算 trapz 维度错误:
%        引入 localGet1DTemperatureProfile 防止把列向量误均值成标量
%
% 使用方式:
%   直接在 MATLAB 命令行执行:
%       runDemoDynamic    % 动力 + 应力波图
%       runDemo           % 准静态 (轴对称示例)
%
% -----------------------------------------------------------------------------
% 主要结构:
%   runDemoDynamic        - 动力演示主入口 (本文件主函数)
%   runDemo               - 准静态演示入口 (局部函数)
%   quickParams / defaultParams
%   runSimulation         - 核心求解驱动
%   buildPulseTrain       - 构建脉冲序列
%   显式热传导求解       - stepHeat1D_explicit / stepHeatAxisymmetric_explicit
%   动力力学求解         - initMechanics1D / stepMechanics1D
%   应力后处理           - quasi-static + 动力波矩阵 assembleMechanicsWaveMatrix
%   可视化               - plotBasic / plotMechanics / plotStressWaveMap
%
%   Perfect Version of simulation！！！！！
%   function runDemoDynamic()包含一维应力分布
%   function runDemo()为简要版本
% -----------------------------------------------------------------------------
% 版本: 2025-10-01
% -----------------------------------------------------------------------------

function runDemoDynamic()
    fprintf('[runDemoDynamic] Start 1D thermoelastic wave demo...\n');
    p = quickParams();
    p.geometry.mode = '1D';
    p.multiPulse.Np = 2;
    p.pulse.single.tau = 120e-9;
    p.sim.dt = 1.5e-9;
    p.mechanics.enableDynamic = true;
    p.mechanics.dampingRatio = 0.02;
    p.mechanics.boundaryTop = 'free';
    p.mechanics.boundaryBottom = 'fixed';
    p.mechanics.recordEvery = 30;
    p.output.verbose = true;
    p.output.progressEvery = 600;
    results = runSimulation(p);
    summarizeResults(results);
    plotBasic(results);
    plotMechanics(results);
    plotStressWaveMap(results);   % σ(z,t) 分布图
    fprintf('[runDemoDynamic] Done.\n');
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Quasi-static demo (axisymmetric)
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function runDemo()
    fprintf('[runDemo] Start demo (quasi-static stress)...\n');
    p = quickParams();
    p.geometry.mode = 'axisymmetric';
    p.multiPulse.Np = 3;
    p.multiPulse.repPeriod = 2e-6;
    p.pulse.single.shape = 'gaussian';
    p.sim.dt = 3e-9;
    p.output.verbose = true;
    p.output.progressEvery = 800;
    p.output.minorProgress = true;
    p.thermal.storeTemperatureHistory = false;
    p.stress.storeHistory = true;
    p.stress.recordEvery = 120;
    p.mechanics.enableDynamic = false;
    results = runSimulation(p);
    summarizeResults(results);
    plotBasic(results);
    fprintf('[runDemo] Done.\n');
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Quick small param set
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function p = quickParams()
    p = defaultParams();
    p.mesh.Nz = 100;
    p.mesh.Nr = 60;
    p.pulse.single.E_pulse = 15;
    p.multiPulse.Np = 2;
    p.sim.tailFactor = 4;
    p.ablation.use_log = true;
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Default parameters
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function p = defaultParams()
    p = struct();
    % Geometry
    p.geometry.D = 0.02;
    p.geometry.H = 0.004;
    p.geometry.mode = '1D';  % '1D' or 'axisymmetric'
    % Mesh
    p.mesh.Nz = 220;
    p.mesh.Nr = 120;
    p.mesh.rStretch = 1.0;

    % Material
    p.material.rho = 1350;
    p.material.c_p = 1200;
    p.material.k = 0.35;
    p.material.alpha_linexp = 4e-5;
    p.material.E = 8e9;
    p.material.nu = 0.25;
    p.material.T0 = 300;
    p.material.T_vap = 900;
    p.material.L_vap = 2.5e6;
    p.material.mu = 800; % absorption coefficient
    p.material.surface_reflect = 0.0;

    % Physics constants
    p.physics.k_B = 1.380649e-23;
    p.physics.N_A = 6.02214076e23;
    p.physics.M_mol = 0.025;

    % Single pulse
    p.pulse.single.E_pulse = 50;
    p.pulse.single.tau = 200e-9;
    p.pulse.single.shape = 'gaussian';
    p.pulse.single.t_rise = 0.2 * p.pulse.single.tau;
    p.pulse.single.t_fall = 0.8 * p.pulse.single.tau;

    % Multi-pulse
    p.multiPulse.Np = 1;
    p.multiPulse.repPeriod = 5e-6;
    p.multiPulse.customStartTimes = [];
    p.multiPulse.energyScaling = 'uniform';
    p.multiPulse.energyList = [];

    % Total simulation time
    p.sim.tailFactor = 5;
    p.sim.dt = 2e-9;

    % Ablation
    p.ablation.use_log = true;
    p.ablation.dynamicSurfaceUpdate = false;

    % Thermal history
    p.thermal.storeTemperatureHistory = true;
    p.thermal.recordEvery = 20;

    % Quasi-static stress
    p.stress.compute = true;
    p.stress.mode = 'auto';
    p.stress.storeHistory = true;
    p.stress.recordEvery = 50;
    p.stress.maxSnapshots = 200;

    % Output
    p.output.verbose = true;
    p.output.progressEvery = 1000;
    p.output.minorProgress = false;
    p.output.estimateOpLimit = 3e8;
    p.output.autoDownscale = true;

    % Dynamic thermoelastic wave (1D)
    p.mechanics.enableDynamic = false;
    p.mechanics.dampingRatio = 0.02;
    p.mechanics.boundaryTop = 'free';
    p.mechanics.boundaryBottom = 'fixed';
    p.mechanics.storeHistory = true;
    p.mechanics.recordEvery = 30;
    p.mechanics.maxSnapshots = 300;
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Main simulation
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function results = runSimulation(p)
    tStartAll = tic;
    try
        if p.output.verbose
            fprintf('[runSimulation] Validate parameters...\n');
        end
        p = validateAndComplete(p);

        if p.output.verbose
            fprintf('[runSimulation] Build pulse train...\n');
        end
        pulse = buildPulseTrain(p);

        % Grid
        if p.output.verbose
            fprintf('[runSimulation] Build grid (%s)...\n', p.geometry.mode);
        end
        switch p.geometry.mode
            case '1D'
                [z, dz] = buildGrid1D(p);
                r = 0; dr = [];
            case 'axisymmetric'
                [r, dr, z, dz] = buildGridAxisymmetric(p);
            otherwise
                error('Unknown geometry.mode=%s', p.geometry.mode);
        end

        dt = p.sim.dt;
        alpha = p.material.k/(p.material.rho*p.material.c_p);
        if strcmp(p.geometry.mode,'1D')
            dt_lim_heat = dz^2/(2*alpha);
        else
            mean_dr = mean(diff(r));
            dt_lim_heat = 1/(2*alpha*(1/dz^2 + 1/( (mean_dr)^2 + eps )));
        end

        dt_new = dt;
        if p.mechanics.enableDynamic
            if ~strcmp(p.geometry.mode,'1D')
                warning('[runSimulation] Dynamic wave only supported for 1D. Disabling.');
                p.mechanics.enableDynamic = false;
            else
                cL = sqrt(p.material.E / p.material.rho);
                dt_lim_wave = 0.9 * dz / cL;
                dt_new = min([dt, 0.9*dt_lim_heat, dt_lim_wave]);
            end
        else
            if dt > dt_lim_heat
                warning('dt=%.3e > thermal limit %.3e (explicit may be unstable)', dt, dt_lim_heat);
            end
        end

        if abs(dt_new - dt) > 1e-15
            if p.output.verbose
                fprintf('[runSimulation] Adjust dt for stability: %.3e -> %.3e\n', dt, dt_new);
            end
            dt = dt_new;
            p.sim.dt = dt;
            pulse = buildPulseTrain(p);  % Rebuild with new dt
        end

        Nt = numel(pulse.time);

        % Init temperature
        switch p.geometry.mode
            case '1D'
                Nz = numel(z);
                T = p.material.T0*ones(Nz,1);
            otherwise
                Nr = numel(r); Nz = numel(z);
                T = p.material.T0*ones(Nr,Nz);
        end

        hist = initHistory(p, pulse, r, z);
        pulseIndices = pulse.pulseIndices;
        nPulses = size(pulseIndices,1);

        cumulativeAblation = 0;
        ablationPerPulse = zeros(nPulses,1);
        mEjectPerPulse = zeros(nPulses,1);
        impulsePerPulse = zeros(nPulses,1);

        A_face = pi*(p.geometry.D/2)^2;
        M_target_initial = A_face * p.geometry.H * p.material.rho;

        qGeomFactor = (1 - exp(-p.material.mu * p.geometry.H));
        Eabs_surface_areal_cum = 0;
        Eabs_total_areal_cum = 0;
        currentPulse = 1;
        pulseEndList = pulseIndices(:,2);

        mech = [];
        if p.mechanics.enableDynamic
            mech = initMechanics1D(p, Nz, z);
        end

        if p.output.verbose
            fprintf('[runSimulation] Time stepping (%d steps)...\n', Nt);
        end
        lastPrint = 0;

        for it = 1:Nt
            I_abs_surface = pulse.I_abs_surface(it);
            qv_z = p.material.mu * I_abs_surface * exp(-p.material.mu * z(:)');

            dE_surface = I_abs_surface * dt;
            Eabs_surface_areal_cum = Eabs_surface_areal_cum + dE_surface;
            dE_total_areal = I_abs_surface * qGeomFactor * dt;
            Eabs_total_areal_cum = Eabs_total_areal_cum + dE_total_areal;

            % Heat step
            switch p.geometry.mode
                case '1D'
                    T = stepHeat1D_explicit(T, qv_z, p, dz, dt);
                otherwise
                    T = stepHeatAxisymmetric_explicit(T, qv_z, p, dr, dz, dt, r);
            end

            % Dynamic mechanics
            if p.mechanics.enableDynamic
                mech = stepMechanics1D(mech, T, p, dz, dt);
                if p.mechanics.storeHistory && mod(it, p.mechanics.recordEvery)==0
                    hist = recordMechHistory(hist, mech, it);
                end
            end

            % Record thermal history
            hist = recordHistory(p, hist, it, T, I_abs_surface, ...
                                 Eabs_surface_areal_cum, Eabs_total_areal_cum, cumulativeAblation);

            % Quasi-static stress snapshots
            if p.stress.compute && hist.doStressRecord && (mod(it, p.stress.recordEvery)==0)
                hist = updateStressHistory(p, hist, T, r, z, it);
            end

            % Ablation per pulse
            if currentPulse <= nPulses && it == pulseEndList(currentPulse)
                idxRange = pulseIndices(currentPulse,1):pulseIndices(currentPulse,2);
                E_surf_pulse = trapz(pulse.time(idxRange), pulse.I_abs_surface(idxRange));
                E_tot_pulse  = E_surf_pulse * qGeomFactor;
                abl = computeAblationPerPulse(p, E_surf_pulse, E_tot_pulse);
                cumulativeAblation = cumulativeAblation + abl.delta_eff;
                ablationPerPulse(currentPulse) = abl.delta_eff;
                m_eject_pulse = abl.delta_eff * A_face * p.material.rho;
                v_eject = sqrt( 8 * p.physics.k_B * p.material.T_vap / ...
                         (pi * (p.physics.M_mol / p.physics.N_A)) );
                J_area_pulse = (m_eject_pulse / A_face) * v_eject;
                impulsePerPulse(currentPulse) = J_area_pulse * A_face;
                mEjectPerPulse(currentPulse) = m_eject_pulse;
                currentPulse = currentPulse + 1;
            end

            % Progress
            if p.output.verbose && (it - lastPrint >= p.output.progressEvery)
                fprintf('  Progress %6.2f%%  (step %d/%d)  Ablation=%.3e m\n', ...
                        100*it/Nt, it, Nt, cumulativeAblation);
                lastPrint = it;
            elseif p.output.minorProgress && p.output.verbose ...
                    && mod(it, max(1, p.output.progressEvery/10))==0
                fprintf('.');
            end
        end
        if p.output.minorProgress && p.output.verbose
            fprintf('\n');
        end

        totalEjectMass = sum(mEjectPerPulse);
        totalImpulse = sum(impulsePerPulse);
        v_target = totalImpulse / (M_target_initial - 0.5*totalEjectMass);

        if p.stress.compute
            finalStress = computeFinalStressField(p, T, r, z);
        else
            finalStress = [];
        end

        results = struct();
        results.params = p;
        results.mesh.r = r;
        results.mesh.z = z;
        results.time = pulse.time;
        results.temperature.final = T;
        results.temperature.historyInfo = hist.historyInfo;
        results.ablation.cumulativeThickness = cumulativeAblation;
        results.ablation.perPulse = ablationPerPulse;
        results.ablation.massPerPulse = mEjectPerPulse;
        results.ablation.totalMass = totalEjectMass;
        results.impulse.perPulse = impulsePerPulse;
        results.impulse.totalImpulse = totalImpulse;
        results.impulse.v_target = v_target;
        results.energy.surfaceAbsorbedAreal = Eabs_surface_areal_cum;
        results.energy.totalAbsorbedAreal = Eabs_total_areal_cum;
        results.history = hist;
        results.stress.final = finalStress;
        if p.mechanics.enableDynamic
            results.mechanics.final = mech;
            if p.mechanics.storeHistory && ~isempty(hist.mechSnapshots)
                [sigmaMatrix, times, zvec] = assembleMechanicsWaveMatrix(hist);
                results.mechanics.wave = struct('sigmaMatrix',sigmaMatrix, ...
                                                'times',times, 'z',zvec);
            end
        end

        if p.output.verbose
            fprintf('[runSimulation] Done. Elapsed %.2f s\n', toc(tStartAll));
        end
    catch ME
        fprintf(2,'[runSimulation] ERROR: %s\n', ME.message);
        for k=1:numel(ME.stack)
            fprintf(2,'  at %s (line %d)\n', ME.stack(k).name, ME.stack(k).line);
        end
        rethrow(ME);
    end
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Validate & operation count
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function p = validateAndComplete(p)
    if ~isempty(p.multiPulse.customStartTimes)
        tStarts = sort(p.multiPulse.customStartTimes(:));
        Np = numel(tStarts);
    else
        Np = p.multiPulse.Np;
        tStarts = (0:Np-1)' * p.multiPulse.repPeriod;
    end
    p.multiPulse.effectiveStarts = tStarts;
    pulseLen = p.sim.tailFactor * p.pulse.single.tau;
    p.sim.tEnd = tStarts(end) + pulseLen;

    if strcmp(p.multiPulse.energyScaling,'uniform')
        p.multiPulse.energyList = p.pulse.single.E_pulse * ones(Np,1);
    else
        if numel(p.multiPulse.energyList) ~= Np
            error('energyList length mismatch Np');
        end
    end
    if strcmp(p.stress.mode,'auto')
        if strcmp(p.geometry.mode,'1D')
            p.stress.mode = '1D';
        else
            p.stress.mode = 'axisymmetric';
        end
    end
    if ~p.stress.compute
        p.stress.mode = 'none';
    end

    Nt_est = ceil(p.sim.tEnd / p.sim.dt);
    if strcmp(p.geometry.mode,'1D')
        opsEst = p.mesh.Nz * Nt_est;
    else
        opsEst = p.mesh.Nz * p.mesh.Nr * Nt_est;
    end
    if opsEst > p.output.estimateOpLimit
        warning('Estimated ops %.2e > limit %.2e', opsEst, p.output.estimateOpLimit);
        if p.output.autoDownscale
            scale = sqrt(p.output.estimateOpLimit/opsEst);
            if strcmp(p.geometry.mode,'1D')
                newNz = max(20, round(p.mesh.Nz*scale));
                fprintf('  Auto downscale Nz: %d -> %d\n', p.mesh.Nz, newNz);
                p.mesh.Nz = newNz;
            else
                newNz = max(30, round(p.mesh.Nz*scale));
                newNr = max(30, round(p.mesh.Nr*scale));
                fprintf('  Auto downscale (Nr,Nz): (%d,%d)->(%d,%d)\n', ...
                         p.mesh.Nr,p.mesh.Nz,newNr,newNz);
                p.mesh.Nr = newNr; p.mesh.Nz = newNz;
            end
        end
    end
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Pulse train
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function pulse = buildPulseTrain(p)
    dt = p.sim.dt;
    time = (0:dt:p.sim.tEnd).';
    Nt = numel(time);
    Np = numel(p.multiPulse.effectiveStarts);
    A_face = pi*(p.geometry.D/2)^2;

    I_incident = zeros(Nt,1);
    pulseIndices = zeros(Np,2);
    for ip = 1:Np
        t0 = p.multiPulse.effectiveStarts(ip);
        rel_t = time - t0;
        I_rel = singlePulseShape(rel_t, p);
        area_rel = trapz(time, I_rel);
        if area_rel <= 0, continue; end
        E_pulse = p.multiPulse.energyList(ip);
        E_areal = E_pulse / A_face;
        I_this = I_rel / area_rel * E_areal;
        I_incident = I_incident + I_this;
        idxPulse = find(I_rel > 1e-6*max(I_rel));
        if isempty(idxPulse)
            idxPulse = find(rel_t>=0 & rel_t<=p.pulse.single.tau);
        end
        pulseIndices(ip,1) = min(idxPulse);
        pulseIndices(ip,2) = max(idxPulse);
    end
    I_abs_surface = (1 - p.material.surface_reflect) * I_incident;
    pulse = struct('time',time,'I_incident',I_incident,...
                   'I_abs_surface',I_abs_surface,'pulseIndices',pulseIndices);
end

function I_rel = singlePulseShape(t, p)
    tau = p.pulse.single.tau;
    switch lower(p.pulse.single.shape)
        case 'square'
            I_rel = double(t>=0 & t<=tau);
        case 'gaussian'
            sigma = tau/(2*sqrt(2*log(2)));
            tc = tau/2;
            I_rel = exp(-0.5*((t-tc)/sigma).^2);
            I_rel(t<0)=0;
        case 'exponential'
            tr = p.pulse.single.t_rise; tf = p.pulse.single.t_fall;
            tpos = max(t,0);
            I_rel = (1-exp(-tpos/tr)).*exp(-tpos/tf);
        otherwise
            error('Unknown pulse shape %s', p.pulse.single.shape);
    end
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Grids
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function [z, dz] = buildGrid1D(p)
    z = linspace(0, p.geometry.H, p.mesh.Nz).';
    dz = z(2)-z(1);
end

function [r, dr, z, dz] = buildGridAxisymmetric(p)
    R = p.geometry.D/2;
    Nr = p.mesh.Nr;
    if abs(p.mesh.rStretch-1)<1e-12
        r = linspace(0,R,Nr).';
    else
        xi = linspace(0,1,Nr).';
        s = p.mesh.rStretch;
        r = R * (exp(s*xi)-1)/(exp(s)-1);
    end
    dr = mean(diff(r));
    z = linspace(0,p.geometry.H,p.mesh.Nz).';
    dz = z(2)-z(1);
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Explicit heat stepping
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function Tnew = stepHeat1D_explicit(T, qv_z, p, dz, dt)
    rho = p.material.rho; cp = p.material.c_p; k = p.material.k;
    alpha = k/(rho*cp); Nz = numel(T);
    rcoef = alpha*dt/dz^2;
    Tnew = T;
    for kzi=2:Nz-1
        Tnew(kzi)=T(kzi)+rcoef*(T(kzi+1)-2*T(kzi)+T(kzi-1))+dt*qv_z(kzi)/(rho*cp);
    end
    % Neumann 近似
    Tnew(1)=T(1)+rcoef*(T(2)-2*T(1)+T(2))+dt*qv_z(1)/(rho*cp);
    Tnew(end)=T(end)+rcoef*(T(end-1)-2*T(end)+T(end-1))+dt*qv_z(end)/(rho*cp);
end

function Tnew = stepHeatAxisymmetric_explicit(T, qv_z, p, dr, dz, dt, r)
    rho = p.material.rho; cp=p.material.c_p; k=p.material.k;
    alpha = k/(rho*cp);
    [Nr,Nz] = size(T);
    Tnew = T;
    qv_mat = repmat(qv_z, Nr,1);
    r2 = dr^2; z2=dz^2;
    for i=1:Nr
        r_i = r(min(i,end));
        for kzi=1:Nz
            if Nr==1
                radialTerm = 0;
            else
                if i==1
                    radialTerm = 2*(T(2,kzi)-T(1,kzi))/r2;
                elseif i==Nr
                    T_ip = T(i-1,kzi); T_im = T(i-1,kzi); T_i = T(i,kzi);
                    radialTerm = ((r_i)*(T_ip - T_i)/dr - (r_i)*(T_i - T_im)/dr)/(r_i*dr);
                else
                    T_ip=T(i+1,kzi); T_im=T(i-1,kzi); T_i=T(i,kzi);
                    r_ip = 0.5*(r(i)+r(i+1));
                    r_im = 0.5*(r(i)+r(i-1));
                    radialTerm = ( (r_ip*(T_ip - T_i)/dr - r_im*(T_i - T_im)/dr ) )/(r_i*dr);
                end
            end
            if Nz==1
                zTerm=0;
            else
                if kzi==1
                    zTerm=2*(T(i,2)-T(i,1))/z2;
                elseif kzi==Nz
                    zTerm=2*(T(i,Nz-1)-T(i,Nz))/z2;
                else
                    zTerm=(T(i,kzi+1)-2*T(i,kzi)+T(i,kzi-1))/z2;
                end
            end
            Tnew(i,kzi)=T(i,kzi)+dt*(alpha*(radialTerm+zTerm)) + dt*qv_mat(i,kzi)/(rho*cp);
        end
    end
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Ablation per pulse
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function abl = computeAblationPerPulse(p, E_surf_areal, E_tot_areal)
    denom = p.material.rho*(p.material.c_p*(p.material.T_vap - p.material.T0)+p.material.L_vap);
    delta_lin = E_surf_areal/denom;
    if p.ablation.use_log
        delta_log = (1/p.material.mu)*log(1 + p.material.mu*E_tot_areal/denom);
        delta_eff = min(delta_log, 0.9*p.geometry.H);
        method='log';
    else
        delta_log = NaN;
        delta_eff = min(delta_lin, 0.9*p.geometry.H);
        method='linear';
    end
    abl = struct('delta_lin',delta_lin,'delta_log',delta_log,'delta_eff',delta_eff,'method',method);
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% History init and update
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function hist = initHistory(p, pulse, r, z)
    Nt = numel(pulse.time);
    hist.time = pulse.time;
    hist.doTempRecord = p.thermal.storeTemperatureHistory;
    hist.doStressRecord= p.stress.storeHistory && p.stress.compute;
    hist.tempSnapshots = {};
    hist.tempTimes = [];
    hist.surfaceEnergyCum = zeros(Nt,1);
    hist.totalEnergyCum = zeros(Nt,1);
    hist.cumulativeAblation = zeros(Nt,1);
    hist.surfaceTemperature = zeros(Nt,1);
    if hist.doStressRecord
        hist.stressTimes = [];
        hist.stressSnapshots = {};
        hist.stressCount = 0;
    end
    hist.mechSnapshots = {};
    hist.mechTimes = [];
    hist.mechCount = 0;
    hist.historyInfo = struct('tempSnapshotsRecorded',0,'stressSnapshotsRecorded',0,'mechSnapshotsRecorded',0);
    hist.r = r; hist.z = z;
end

function hist = recordHistory(p, hist, it, T, ~, EsurfCum, EtotCum, cumAbl)
    hist.surfaceEnergyCum(it)=EsurfCum;
    hist.totalEnergyCum(it)=EtotCum;
    hist.cumulativeAblation(it)=cumAbl;
    if ismatrix(T) && size(T,2)>1 && size(T,1)>1
        hist.surfaceTemperature(it)=mean(T(:,1));
    else
        hist.surfaceTemperature(it)=T(1);
    end
    if hist.doTempRecord && (mod(it, p.thermal.recordEvery)==0)
        hist.tempSnapshots{end+1}=T;
        hist.tempTimes(end+1,1)=hist.time(it);
        hist.historyInfo.tempSnapshotsRecorded=numel(hist.tempSnapshots);
    end
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Quasi-static stress (with safe 1D profile extraction)
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function hist = updateStressHistory(p, hist, T, r, z, it)
    if strcmp(p.stress.mode,'none'), return; end
    switch p.stress.mode
        case '1D'
            Tz = localGet1DTemperatureProfile(T);
            sigma = compute1DQuasiStaticStress(p, z, Tz);
            snapshot = struct('sigma',sigma,'z',z);
        case 'axisymmetric'
            [Nr,~] = size(T);
            Nz = numel(z);
            sigmaMat = zeros(Nr,Nz);
            for ir=1:Nr
                sigmaMat(ir,:) = compute1DQuasiStaticStress(p, z, T(ir,:)');
            end
            snapshot = struct('sigma_z_like',sigmaMat,'r',r,'z',z);
        otherwise
            snapshot = [];
    end
    hist.stressCount = hist.stressCount+1;
    if hist.stressCount <= p.stress.maxSnapshots
        hist.stressSnapshots{end+1}=snapshot;
        hist.stressTimes(end+1,1)=hist.time(it);
        hist.historyInfo.stressSnapshotsRecorded = numel(hist.stressSnapshots);
    end
end

function sigma = compute1DQuasiStaticStress(p, z, Tz)
    assert(isvector(z) && isvector(Tz) && numel(z)==numel(Tz), ...
        'compute1DQuasiStaticStress: z/Tz size mismatch (|z|=%d, |Tz|=%d).', numel(z), numel(Tz));
    dT = Tz - p.material.T0;
    dTmean = trapz(z,dT)/(z(end)-z(1));
    sigma = p.material.E * p.material.alpha_linexp /(1 - p.material.nu) * (dT - dTmean);
end

function finalStress = computeFinalStressField(p, T, r, z)
    if strcmp(p.stress.mode,'1D')
        Tz = localGet1DTemperatureProfile(T);
        sigma = compute1DQuasiStaticStress(p, z, Tz);
        finalStress = struct('mode','1D','z',z,'sigma',sigma);
    elseif strcmp(p.stress.mode,'axisymmetric')
        Nr = size(T,1); Nz=size(T,2);
        sigmaMat = zeros(Nr,Nz);
        for ir=1:Nr
            sigmaMat(ir,:) = compute1DQuasiStaticStress(p, z, T(ir,:)');
        end
        finalStress = struct('mode','axisymmetric','r',r,'z',z,'sigma_z_like',sigmaMat);
    else
        finalStress = struct('mode','none');
    end
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Dynamic thermoelastic 1D: init and step
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function mech = initMechanics1D(p, Nz, z)
    mech = struct();
    mech.u_old = zeros(Nz,1);
    mech.u = zeros(Nz,1);
    mech.u_new = zeros(Nz,1);
    mech.z = z;
    mech.E = p.material.E;
    mech.alpha = p.material.alpha_linexp;
    mech.rho = p.material.rho;
    mech.T0 = p.material.T0;
    mech.dampingRatio = p.mechanics.dampingRatio;
    mech.boundaryTop = p.mechanics.boundaryTop;
    mech.boundaryBottom = p.mechanics.boundaryBottom;
    mech.sigma = zeros(Nz,1);
end

function mech = stepMechanics1D(mech, T, ~, dz, dt)
    E = mech.E; rho = mech.rho; alpha = mech.alpha; T0 = mech.T0;
    u = mech.u; u_old = mech.u_old;
    Nz = numel(u);

    % Temperature gradient
    Tz = zeros(Nz,1);
    for i=2:Nz-1
        Tz(i) = (T(i+1)-T(i-1))/(2*dz);
    end
    Tz(1) = (T(2)-T(1))/dz;
    Tz(end) = (T(end)-T(end-1))/dz;

    c1 = (dt^2 / rho) * E / dz^2;
    for i=2:Nz-1
        lap_u = (u(i+1)-2*u(i)+u(i-1));
        thermF = -E*alpha*Tz(i);
        mech.u_new(i) = 2*u(i) - u_old(i) + c1*lap_u + (dt^2/rho)*thermF;
    end

    % Boundary conditions
    switch mech.boundaryTop
        case 'free'
            mech.u_new(1) = u(2) - dz*alpha*(T(1)-T0);
        case 'fixed'
            mech.u_new(1) = 0;
        otherwise
            mech.u_new(1) = u(1);
    end
    switch mech.boundaryBottom
        case 'fixed'
            mech.u_new(Nz) = 0;
        case 'free'
            mech.u_new(Nz) = u(Nz-1) + dz*alpha*(T(Nz)-T0);
        otherwise
            mech.u_new(Nz) = u(Nz);
    end

    % Simple damping
    xi = mech.dampingRatio;
    if xi > 0
        mech.u_new = mech.u_new - 2*xi*(u - u_old);
    end

    % Stress
    sigma = zeros(Nz,1);
    for i=2:Nz-1
        uz = (mech.u_new(i+1)-mech.u_new(i-1))/(2*dz);
        sigma(i) = E * (uz - alpha*(T(i)-T0));
    end
    sigma(1)= E*((mech.u_new(2)-mech.u_new(1))/dz - alpha*(T(1)-T0));
    sigma(end)= E*((mech.u_new(end)-mech.u_new(end-1))/dz - alpha*(T(end)-T0));
    mech.sigma = sigma;

    mech.u_old = u;
    mech.u = mech.u_new;
end

function hist = recordMechHistory(hist, mech, it)
    hist.mechCount = hist.mechCount + 1;
    snap = struct('u',mech.u,'sigma',mech.sigma,'z',mech.z);
    hist.mechSnapshots{hist.mechCount} = snap;
    hist.mechTimes(hist.mechCount,1) = hist.time(it);
    hist.historyInfo.mechSnapshotsRecorded = hist.mechCount;
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Assemble σ(z,t) matrix
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function [sigmaMatrix, times, zvec] = assembleMechanicsWaveMatrix(hist)
    if ~isfield(hist,'mechSnapshots') || isempty(hist.mechSnapshots)
        sigmaMatrix = []; times = []; zvec = [];
        return;
    end
    nS = numel(hist.mechSnapshots);
    zvec = hist.mechSnapshots{1}.z;
    Nz = numel(zvec);
    sigmaMatrix = zeros(Nz, nS);
    for k=1:nS
        sigmaMatrix(:,k) = hist.mechSnapshots{k}.sigma;
    end
    times = hist.mechTimes(:).';
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Local helper: safe 1D temperature profile
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function Tz = localGet1DTemperatureProfile(T)
    if isvector(T)
        Tz = T(:);
    elseif size(T,1)>1 && size(T,2)>1     % 2D (Nr×Nz)
        Tz = mean(T,1).';
    elseif size(T,2)==1
        Tz = T;
    else
        Tz = T(:);
    end
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Summary
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function summarizeResults(results)
    p = results.params;
    fprintf('\n===== Simulation Summary =====\n');
    fprintf('Mode: %s | Pulses: %d\n', p.geometry.mode, numel(p.multiPulse.effectiveStarts));
    fprintf('Surface absorbed energy: %.3e J/m^2\n', results.energy.surfaceAbsorbedAreal);
    fprintf('Total (volumetric) absorbed energy: %.3e J/m^2\n', results.energy.totalAbsorbedAreal);
    fprintf('Cumulative ablation thickness: %.3e m\n', results.ablation.cumulativeThickness);
    fprintf('Total ejecta mass: %.3e kg\n', results.ablation.totalMass);
    fprintf('Total impulse: %.3e N*s\n', results.impulse.totalImpulse);
    fprintf('Target velocity estimate: %.3e m/s\n', results.impulse.v_target);
    if isfield(results,'stress') && ~isempty(results.stress.final)
        if strcmp(results.stress.final.mode,'1D')
            fprintf('Final max quasi-static stress: %.3e Pa\n', max(results.stress.final.sigma));
        elseif strcmp(results.stress.final.mode,'axisymmetric')
            fprintf('Final max quasi-static stress (axisym approx): %.3e Pa\n', max(results.stress.final.sigma_z_like(:)));
        end
    end
    if isfield(results,'mechanics') && ~isempty(results.mechanics)
        fprintf('Final max dynamic sigma: %.3e Pa\n', max(results.mechanics.final.sigma));
        if isfield(results.mechanics,'wave')
            fprintf('Dynamic wave snapshots: %d\n', size(results.mechanics.wave.sigmaMatrix,2));
        end
    end
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Basic plots
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function plotBasic(results)
    if ~isfield(results,'history'), return; end
    p = results.params; t = results.time;
    figure('Name','Surface Temperature','Color','w');
    plot(t*1e6, results.history.surfaceTemperature,'LineWidth',1.6);
    xlabel('Time (us)'); ylabel('Surface T (K)');
    title('Surface Temperature'); grid on;

    figure('Name','Cumulative Surface Energy','Color','w');
    plot(t*1e6, results.history.surfaceEnergyCum,'LineWidth',1.6);
    xlabel('Time (us)'); ylabel('E_surf (J/m^2)');
    title('Cumulative Absorbed Surface Energy'); grid on;

    Tfinal = results.temperature.final;
    if strcmp(p.geometry.mode,'1D')
        z = results.mesh.z;
        figure('Name','Final Temperature 1D','Color','w');
        plot(Tfinal, z*1e3,'LineWidth',2);
        set(gca,'YDir','reverse'); xlabel('T (K)'); ylabel('z (mm)'); grid on;
        title('Final Temperature (1D)');
    else
        r = results.mesh.r; z = results.mesh.z;
        figure('Name','Final Temperature Axisymmetric','Color','w');
        imagesc(r*1e3, z*1e3, Tfinal.'); axis xy; colorbar;
        xlabel('r (mm)'); ylabel('z (mm)'); title('Final T (K)');
    end

    if isfield(results,'stress') && ~isempty(results.stress.final) ...
            && ~strcmp(results.stress.final.mode,'none')
        if strcmp(results.stress.final.mode,'1D')
            figure('Name','Final Stress 1D (Quasi-static)','Color','w');
            plot(results.stress.final.sigma*1e-6, results.mesh.z*1e3,'LineWidth',2);
            set(gca,'YDir','reverse'); xlabel('sigma (MPa)'); ylabel('z (mm)');
            title('Final Thermal Stress (Quasi-static)'); grid on;
        else
            figure('Name','Final Stress Axisymmetric','Color','w');
            imagesc(results.mesh.r*1e3, results.mesh.z*1e3, ...
                     results.stress.final.sigma_z_like.'*1e-6); axis xy; colorbar;
            xlabel('r (mm)'); ylabel('z (mm)');
            title('Final sigma_z_like (MPa) (Approx)');
        end
    end

    figure('Name','Ablation per Pulse','Color','w');
    bar(results.ablation.perPulse*1e6);
    xlabel('Pulse #'); ylabel('Ablation (um)');
    title('Per-Pulse Ablation'); grid on;
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Dynamic mechanics plots
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function plotMechanics(results)
    if ~isfield(results,'mechanics') || isempty(results.mechanics)
        fprintf('[plotMechanics] No dynamic mechanics data.\n');
        return;
    end
    hist = results.history;
    if ~isfield(hist,'mechSnapshots') || isempty(hist.mechSnapshots)
        fprintf('[plotMechanics] No dynamic snapshots recorded.\n');
        return;
    end
    figure('Name','Dynamic Stress Evolution','Color','w');
    hold on;
    maxPlots = min(5,numel(hist.mechSnapshots));
    cmap = lines(maxPlots);
    step = max(1, floor(numel(hist.mechSnapshots)/maxPlots));
    idxList = 1:step:numel(hist.mechSnapshots);
    idxList = idxList(1:maxPlots);
    for k=1:numel(idxList)
        snap = hist.mechSnapshots{idxList(k)};
        plot(snap.sigma*1e-6, snap.z*1e3,'Color',cmap(k,:),'LineWidth',1.4, ...
            'DisplayName',sprintf('t=%.3f us', hist.mechTimes(idxList(k))*1e6));
    end
    set(gca,'YDir','reverse');
    xlabel('sigma (MPa)'); ylabel('z (mm)');
    title('Dynamic Thermoelastic Wave (Selected Snapshots)');
    legend('Location','best'); grid on;
    hold off;

    figure('Name','Dynamic Displacement (Final)','Color','w');
    final = results.mechanics.final;
    plot(final.u*1e9, final.z*1e3,'LineWidth',2);
    set(gca,'YDir','reverse');
    xlabel('u (nm)'); ylabel('z (mm)');
    title('Final Displacement (Dynamic)'); grid on;
end

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Stress wave σ(z,t) map
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function plotStressWaveMap(results)
    if ~isfield(results,'mechanics') || ~isfield(results.mechanics,'wave')
        fprintf('[plotStressWaveMap] No wave matrix found.\n');
        return;
    end
    wave = results.mechanics.wave;
    if isempty(wave.sigmaMatrix)
        fprintf('[plotStressWaveMap] Empty sigma matrix.\n');
        return;
    end
    sigmaMPa = wave.sigmaMatrix * 1e-6;
    t_us = wave.times * 1e6;
    z_mm = wave.z * 1e3;
    figure('Name','Stress Wave Map σ(z,t)','Color','w');
    imagesc(t_us, z_mm, sigmaMPa);
    axis xy;
    xlabel('Time (μs)');
    ylabel('z (mm)');
    title('Axial Stress σ(z,t) (MPa)');
    if exist('turbo','file')
        colormap(turbo);
    else
        colormap(parula);
    end
    colorbar;
    smax = max(abs(sigmaMPa(:)));
    if smax>0
        clim([-smax smax]);  % 对称色标便于观察拉/压
    end
end