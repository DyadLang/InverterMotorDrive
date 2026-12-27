# Talk track

Length: 20 minutes. The deck is enough on its own. The live swap in section 4 is optional. Presenter-only facts are at the end.

## 1. Choose your switching frequency in Dyad

- Ask first: "How do you choose the switching frequency today?"
- Say: "I will show one motor drive. We design its control. Then we see the ripple of the real switching."

## 2. One motor drive, as a diagram and as text

- Click Bridge, then Controller, then Motor.
- Say: "The diagram and the text are the same model. You can edit either one."
- Say: "The controller runs on a clock, as it does on your processor."
- Likely question: "Is the motor linear?" Answer: "It has different d-axis and q-axis inductances. It does not have saturation."

## 3. Design the control first, then add the switches

- Click each step. Stop at "Swap one part".
- Say: "The averaged bridge has no switching. That makes it right for control design."
- Say: "The margin uses a continuous copy of the loop with the same values."
- Say: "Now we change one line. We do not touch the solver."
- Likely question: "Your report shows 43.8°." Answer: "The phase margin is 53° at 10 kHz and 65° at 16 kHz. Our limit applies to that margin. The report prints a stricter bound, 43.8° at 16 kHz. A short script calculates the phase margin from the same analysis."
- Likely question: "Do these parts come with Dyad?" Answer: "Not yet. We built them for this example, on the Dyad libraries."
- Likely question: "Why a copy?" Answer: "A clocked controller has no direct linear form. A test compares the copy with the drive."

## 4. One changed line shows what the averaged model hides

- Start with "Averaged bridge". Ask: "What do you expect when the switches are real?"
- Click "Switching bridge".
- Say: "The mean torque does not change. The ripple is now above our limit of 10 %."
- Optional live swap: go to Dyad Studio, with the averaged run open. Do steps 7 to 10 of `by-hand.md`. Come back to slide 6. If the run takes more than one minute, click "Switching bridge" on slide 4 and go on.
- Say during the wait: "Dyad compiles the changed line, then runs the drive with real switching."
- Likely question: "Does the shaft feel this?" Answer: "Very little. The inertia filters it. The ripple matters for peak current, extra motor loss and noise."

## 5. Every result comes from a model that you can open

- Use this slide only if someone asks what is inside. Click the view that answers the question.

## 6. For this device, 16 kHz meets the ripple and loss limits

- The slide opens at 16 kHz. Move the slider to 10 kHz first, then go up.
- Say at 10 and 12 kHz: "Too much ripple."
- Say at 16 kHz: "All three limits are met."
- Say at 20 kHz: "Too much loss."
- Say: "The margin is met at every setting. Ripple and loss decide."
- Say: "These limits are examples. What are yours?"
- Likely question: "Why not 14 kHz?" Answer: "It also passes. The window is about 13.5 to 18 kHz. We simulated 16 kHz."
- Likely question: "Where does the switching loss come from?" Answer: "It is an estimate, 30 µJ for each ampere. A fast device can move the choice to 20 kHz. Use the values for your device."
- Likely question: "And at part load?" Answer: "The ripple in N·m falls only a little. It is a larger part of a small torque. We define the limit at rated torque."

## 7. Three reasons to do this in Dyad

Pick the reason that matches what you heard. Do not read all three.

- If they keep two models: click 1. Say: "One change to the motor data reaches both versions."
- If their switching runs are slow or fail: click 2. Say: "We did not tune the solver. Much tighter settings give the same ripple."
- If their data is in many files: click 3. Say: "Ripple, loss and margin read the same values."
- Likely question: "Will my detailed circuit run like this?" Answer: "We have not shown that. This bridge has ideal edges. Bring your circuit and we will test it."
- Likely question: "How close is the margin model?" Answer: "The peak current agrees within 0.5 A. On the steep rise the curves are up to 12 A apart, because one of them is clocked."
- Likely question: "Other tools can swap a block too." Answer: "Yes. Some do it in text, and special power tools run switching circuits well. Here the swap, the clocked controller, the margin and the switching run are in one project. We did not compare speed with other tools."

## 8. A separate calculation gives the same ripple

- Say: "We wrote a second program without Dyad. It gives the same ripple."
- Say: "It checks the calculation, not the assumptions. There is no hardware test."
- Say: "The model has no saturation. With 30 % less q-axis inductance, 16 kHz misses the ripple limit. Use the inductance at rated current."
- Likely question: "How firm is 16 kHz?" Answer: "It depends on the device. It fails above 34.4 µJ for each ampere, or above 21.3 mΩ. We use 30 µJ and 20 mΩ. Below 27.4 µJ or 19.0 mΩ, 20 kHz passes too."

## 9. Which drive needs a switching frequency next?

- Ask the question and wait.
- Follow-up: "Do you have a control model and a switching model of it? Do they agree?"
- Say: "Send the data before the next call. Then we swap the bridge together."
- Ask for these values: Ld and Lq at rated current, magnet flux, resistance, DC voltage, rated torque and speed, on-resistance and switching energy.
- Say: "If you have bench results, we agree the error limit before we run."

## Presenter only

- For the live swap, do steps 1 to 10 of `by-hand.md` before the call. Then put `AveragedBridge` back, run it, and leave the session open.
- Time the swap in Dyad Studio on the call computer. Do not promise a time before that.
- An engineer puts the customer data in the model and runs it before the next call.
- Run both versions in Dyad once before the call. The first run in a session took 76 s here. After that, the live swap took 31 s from the edited line to the result, timed without Dyad Studio.
- Do not give the example to a customer yet. It needs a library that is still private. Offer the joint call.
- We chose the ripple limit of 10 % after the first run at 10 kHz. We chose the loss budget of 200 W before we calculated a loss.
- There is no hardware comparison. Say so if someone asks.
- Dyad can also step exactly to each switching event. That option is off here, and it failed on this model.
- The loss is reported only. It does not load the DC supply.
- The values are generic. They do not come from a real product.
