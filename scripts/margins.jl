using InverterMotorDriveDemo: DyadControlSystems
const CSB = DyadControlSystems.ControlSystemsBase

"""
    classical_margins(S)

Compute the smallest phase margin (degrees), the smallest gain margin (dB) and the peak
sensitivity of the loop behind a sensitivity function.
"""
function classical_margins(S)
    sensitivity = vec(CSB.freqresp(S.sys, exp10.(range(-1, 5, 20000))))
    L = 1 ./ sensitivity .- 1
    pairs = 1:(length(L) - 1)
    unity = [i for i in pairs if (abs(L[i]) - 1) * (abs(L[i + 1]) - 1) <= 0]
    negative_real = [
        i for
            i in pairs if imag(L[i]) * imag(L[i + 1]) < 0 && real(L[i]) < 0 && abs(L[i]) < 1
    ]
    phase_margin = minimum(180 - abs(rad2deg(angle(L[i]))) for i in unity)
    gain_margin = minimum(-20log10(abs(L[i])) for i in negative_real)
    return phase_margin, gain_margin, maximum(abs, sensitivity)
end
