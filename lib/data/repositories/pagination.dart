/// Contrat de pagination commun. La taille est plafonnée à 50 côté repository.
class PageRequest {
  static const int maximum = 50;
  final int page;
  final int size;

  const PageRequest({this.page = 0, this.size = maximum});

  int get safePage => page < 0 ? 0 : page;
  int get safeSize => size.clamp(1, maximum).toInt();
  int get offset => safePage * safeSize;
}
