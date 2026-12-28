class Bank {
  const Bank(this.id, this.label, {this.active = true});
  static const pichincha = Bank('banco_pichincha', 'Banco Pichincha');
  static const guayaquil = Bank('banco_guayaquil', 'Banco Guayaquil');
  static const pacifico = Bank('banco_del_pacifico', 'Banco del Pacífico');
  static const produbanco = Bank('produbanco', 'Produbanco');
  static const austro = Bank('banco_del_austro', 'Banco del Austro');
  static const bolivariano = Bank('banco_bolivariano', 'Banco Bolivariano');
  static const internacional = Bank(
    'banco_internacional',
    'Banco Internacional',
  );
  static const solidario = Bank('banco_solidario', 'Banco Solidario');
  static const values = [
    pichincha,
    guayaquil,
    pacifico,
    produbanco,
    austro,
    bolivariano,
    internacional,
    solidario,
  ];
  final String id;
  final String label;
  final bool active;
  String? get logoAsset =>
      values.any((bank) => bank.id == id) ? 'assets/images/$id.png' : null;

  static Bank? fromId(Object? id) {
    for (final bank in values) {
      if (bank.id == id) return bank;
    }
    return id is String ? Bank(id, 'Banco no disponible') : null;
  }

  @override
  bool operator ==(Object other) => other is Bank && other.id == id;
  @override
  int get hashCode => id.hashCode;
}
