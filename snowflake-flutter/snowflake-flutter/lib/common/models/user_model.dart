class UserModel {
  final int? id;
  final String? userName;
  final String? nickName;
  final String? avatar;
  final String? deptName;
  final List<String>? roles;
  final List<String>? permissions;

  UserModel({
    this.id,
    this.userName,
    this.nickName,
    this.avatar,
    this.deptName,
    this.roles,
    this.permissions,
  });

  /// 后端 roles/permissions 既可能返回字符串数组，也可能返回对象数组
  /// （如 [{roleKey:'salesman', roleName:'业务员'}]），统一容错成 List<String>，
  /// 避免 `cast<String>()` 在运行期抛 type 'Map' is not a subtype of 'String'。
  static List<String>? _toStringList(dynamic value, {List<String> keys = const []}) {
    if (value is! List) return null;
    final out = <String>[];
    for (final item in value) {
      if (item is Map) {
        for (final k in keys) {
          final v = item[k];
          if (v != null && v.toString().isNotEmpty) {
            out.add(v.toString());
            break;
          }
        }
      } else if (item != null && item.toString().isNotEmpty) {
        out.add(item.toString());
      }
    }
    return out;
  }

  factory UserModel.fromJson(Map<String, dynamic> json) {
    // 兼容两种响应结构: { user: { ... } } 或直接 { ... }
    final user = json['user'] as Map<String, dynamic>? ?? json;
    return UserModel(
      id: (user['userId'] as num?)?.toInt() ?? (user['id'] as num?)?.toInt(),
      userName: user['userName'] as String?,
      nickName: user['nickName'] as String?,
      avatar: user['avatar'] as String?,
      deptName: (json['dept'] as Map<String, dynamic>?)?['deptName'] as String? ??
           (user['dept'] as Map<String, dynamic>?)?['deptName'] as String?,
      roles: _toStringList(json['roles'] ?? user['roles'],
          keys: const ['roleKey', 'roleName', 'name']),
      permissions: _toStringList(json['permissions'] ?? user['permissions'],
          keys: const ['permission', 'perms', 'name']),
    );
  }

  Map<String, dynamic> toJson() => {
        'userId': id,
        'userName': userName,
        'nickName': nickName,
        'avatar': avatar,
        'deptName': deptName,
        'roles': roles,
        'permissions': permissions,
      };
}
