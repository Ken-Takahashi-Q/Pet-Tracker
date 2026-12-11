import 'package:flutter/widgets.dart';
import 'package:flutter_3d_controller/flutter_3d_controller.dart';

import '../pets/pet_clip.dart';

class Pet3dView extends StatefulWidget {
  const Pet3dView({super.key, required this.isCat, this.clip = PetClip.idle});
  final bool isCat;
  final PetClip clip;

  @override
  State<Pet3dView> createState() => _Pet3dViewState();
}

class _Pet3dViewState extends State<Pet3dView> {
  final _controller = Flutter3DController();

  @override
  void didUpdateWidget(Pet3dView old) {
    super.didUpdateWidget(old);
    if (old.clip != widget.clip) _play(widget.clip);
  }

  void _play(PetClip c) => _controller.playAnimation(
    animationName: c.name,
    loopCount: c.loops ? 0 : 1, // 0 = loop, check the package docs
  );

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 160,
      child: Flutter3DViewer(
        controller: _controller,
        src: widget.isCat
            ? 'assets/pets/pet_cat.glb'
            : 'assets/pets/pet_dog.glb',
        onLoad: (_) => _play(PetClip.idle),
      ),
    );
  }
}
