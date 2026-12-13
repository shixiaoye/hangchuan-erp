class ApiResponse<T> {
  final int code;
  final String? msg;
  final T? data;

  ApiResponse({required this.code, this.msg, this.data});

  bool get isSuccess => code == 200 || code == 0;

  factory ApiResponse.fromJson(
    Map<String, dynamic> json,
    T Function(dynamic)? fromJsonT,
  ) {
    return ApiResponse(
      code: json['code'] as int? ?? 0,
      msg: json['msg'] as String?,
      data: json['data'] != null && fromJsonT != null
          ? fromJsonT(json['data'])
          : json['data'] as T?,
    );
  }
}

class PageResult<T> {
  final List<T> rows;
  final int total;
  final int pageNum;
  final int pageSize;

  PageResult({
    required this.rows,
    required this.total,
    required this.pageNum,
    required this.pageSize,
  });

  bool get hasMore => (pageNum * pageSize) < total;

  factory PageResult.fromJson(
    Map<String, dynamic> json,
    T Function(dynamic) fromJsonT,
  ) {
    final list = (json['rows'] as List<dynamic>?)
            ?.map((e) => fromJsonT(e))
            .toList() ??
        [];
    return PageResult(
      rows: list,
      total: json['total'] as int? ?? 0,
      pageNum: json['pageNum'] as int? ?? 1,
      pageSize: json['pageSize'] as int? ?? 10,
    );
  }
}
