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

  factory UserModel.fromJson(Map<String, dynamic> json) {
    // 兼容两种响应结构: { user: { ... } } 或直接 { ... }
    final user = json['user'] as Map<String, dynamic>? ?? json;
    return UserModel(
      id: user['userId'] as int? ?? user['id'] as int?,
      userName: user['userName'] as String?,
      nickName: user['nickName'] as String?,
      avatar: user['avatar'] as String?,
      deptName: (json['dept'] as Map<String, dynamic>?)?['deptName'] as String? ??
           (user['dept'] as Map<String, dynamic>?)?['deptName'] as String?,
      roles: (json['roles'] as List<dynamic>?)?.cast<String>(),
      permissions: (json['permissions'] as List<dynamic>?)?.cast<String>(),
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
