# Stage 6 · Meet the cat

These captures show the running macOS panel with a temporary copy of the starter room. The [morning reference](../Assets/References/morning.png) sets the size and warmth of the tabby on the rug. The [night reference](../Assets/References/rainy-night.png) guides the contrast between the coat and the blue window light.

| Morning | A close look | Rainy night |
| --- | --- | --- |
| ![Starter room](screenshots/stage-6-room.png) | ![Curled ginger tabby, closed eyes and striped tail](screenshots/stage-6-sleep.png) | ![Cat beside warm and cool light](screenshots/stage-6-rain.png) |

## From the rug to the quilt

Click the paw, select **Follow cat** and **Say hello**, then choose **Visit → Chair**. Wait for the landing and choose **Visit → Bed frame**. In the first recording the backrest partly hid the landing. The follow camera now eases toward the open side of the seat. A manual orbit takes priority.

| Jump | Landing | Nap |
| --- | --- | --- |
| ![Paws reaching for the seat](screenshots/stage-6-jump.png) | ![Cat on the chair](screenshots/stage-6-chair.png) | ![Cat resting on a teal duvet](screenshots/stage-6-quilt-detail.png) |

| Ginger | Tuxedo | Silver |
| --- | --- | --- |
| ![Ginger tabby](screenshots/stage-6-hello.png) | ![Black and white coat](screenshots/stage-6-tuxedo.png) | ![Silver tabby](screenshots/stage-6-silver.png) |

## Changing the view

Select a window in Edit to attach curtains and string lights. In View, click the fabric, then the bulbs. To reproduce the night capture, clear the desk and chair from the window, replace the bedside lamp with a turntable, and choose **Rainy night**. The wider sill becomes reachable. Transfer the window to the other wall to move the city, attachments and light together.

| Open curtains | Closed curtains | Watching rain | Moved window |
| --- | --- | --- | --- |
| ![Tied curtains and warm bulbs](screenshots/stage-6-dressed.png) | ![Drawn curtains and colored bulbs](screenshots/stage-6-drawn.png) | ![Cat watching rain on the glass](screenshots/stage-6-window-detail.png) | ![Window and lights on the right wall](screenshots/stage-6-rotated.png) |

## Verification

On Apple silicon with macOS 26.7.3 and Xcode 27.3, 109 hosted tests and 108 SwiftPM tests passed. The two suites overlap. The hosted run adds panel lifecycle coverage.

- Two simulations with the same seed matched for 12,000 steps over ten simulated minutes and visited all ten actions. Tests also cover a command during a jump, lingering attention, deep night, rain and covered windows.
- Mesh checks sample 19 phases of every action for finite, nondegenerate faces and valid texture coordinates. Sleeping poses fit the saved footprint in all four rotations. Stance checks cover walking contacts and paw height during takeoff and landing.
- Scene tests cover live picking on a chair and desk, coat changes on a perch, removal of a support, repeated object instances, blocked paths, window controls on both walls and undo after removal.
- A 480 pt panel with a 960 × 880 drawable submitted 300 frames during five seconds of movement at the 60 fps setting. The 400 pt panel submitted 32 frames in a one-second sample at the 30 fps setting. These are short submission counts. The separate 26-second window recording used a 30 fps capture limit.
- Sleep and three hidden intervals submitted zero frames. The first presentations on reopening took 209, 136 and 118 ms.

## Current limits

One cat explores at a time. Other cats rest at their saved homes. The rig scales to fit small perches. Contact shadows approximate the support below the paws and fade during a jump. Curtain lighting switches when the user clicks while the fabric takes 0.58 seconds to move. The record player is silent. The app is ad hoc signed for preview distribution.
