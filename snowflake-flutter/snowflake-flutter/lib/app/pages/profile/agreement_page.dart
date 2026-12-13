import 'package:flutter/material.dart';
import '../../../common/components/nav_bar.dart';
import '../../../common/theme/app_colors.dart';

/// 用户协议 / 隐私政策
/// 内容说明：本页为 APP 内可查阅的协议文本，与各端实际使用的功能（账号、客户资料、
/// 拍照/录音附件、消息推送）保持一致；如需法务正式版本，替换下方文本即可。
class AgreementPage extends StatelessWidget {
  /// true=隐私政策，false=用户协议
  final bool isPrivacy;

  const AgreementPage({super.key, required this.isPrivacy});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: NavBar(title: isPrivacy ? '隐私政策' : '用户协议'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isPrivacy ? '桁川经营隐私政策' : '桁川经营用户协议',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: kTextPrimary,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                '更新日期：2026年1月1日',
                style: TextStyle(fontSize: 12, color: kTextTertiary),
              ),
              const SizedBox(height: 16),
              ...(isPrivacy ? _privacySections : _agreementSections)
                  .map(_buildSection),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSection(MapEntry<String, String> section) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            section.key,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: kTextPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            section.value,
            style: const TextStyle(
              fontSize: 14,
              height: 1.7,
              color: kTextSecondary,
            ),
          ),
        ],
      ),
    );
  }

  static const List<MapEntry<String, String>> _agreementSections = [
    MapEntry(
      '一、服务说明',
      '本应用为桁川经营业务端，面向企业内业务人员，提供客户、跟进、合同、意向及消息等'
          '业务管理功能。您应使用企业分配的账号登录，并在授权范围内使用相关功能。',
    ),
    MapEntry(
      '二、账号与安全',
      '账号仅限本人使用，不得转借、共享或用于非工作用途。请妥善保管密码，'
          '如发现账号异常或密码泄露，应及时修改密码并联系管理员处理。',
    ),
    MapEntry(
      '三、使用规范',
      '您应保证录入的客户信息、跟进记录、合同及附件真实、合法、有效，'
          '不得录入侵犯他人合法权益或违反法律法规的内容，不得利用本应用从事任何违法活动。',
    ),
    MapEntry(
      '四、数据归属',
      '您在使用过程中产生的业务数据归企业所有。企业有权依据内部管理制度对数据进行'
          '查看、统计、导出和管理。您应在离职或岗位调整时按企业要求完成工作交接。',
    ),
    MapEntry(
      '五、服务变更与中断',
      '因系统升级、维护、网络故障或不可抗力导致服务暂时中断的，我们将尽快恢复，'
          '并在合理范围内减少对您工作的影响。',
    ),
    MapEntry(
      '六、协议更新',
      '我们可能根据业务需要更新本协议，更新后的协议将在应用内公布。'
          '您继续使用本应用即视为接受更新后的协议。',
    ),
  ];

  static const List<MapEntry<String, String>> _privacySections = [
    MapEntry(
      '一、我们收集的信息',
      '1. 账号信息：登录账号、姓名、所属部门、岗位及头像；\n'
          '2. 业务信息：您录入的客户资料、跟进记录、合同、意向单及收款记录；\n'
          '3. 附件信息：您在跟进过程中拍摄的照片、录制的语音、上传的文件；\n'
          '4. 设备与日志信息：设备型号、系统版本、应用版本及必要的操作日志。',
    ),
    MapEntry(
      '二、信息的使用',
      '上述信息仅用于身份认证、业务办理、工作协同、消息通知、问题排查及安全审计，'
          '不会用于与工作无关的用途。',
    ),
    MapEntry(
      '三、设备权限',
      '相机/相册：用于拍摄和上传业务附件；\n'
          '麦克风：用于录制跟进语音及语音转文字；\n'
          '通知：用于接收业务待办与系统消息；\n'
          '存储：用于选择并上传文件。\n'
          '上述权限仅在您主动使用对应功能时调用，您可在系统设置中随时关闭。',
    ),
    MapEntry(
      '四、信息的存储与保护',
      '数据存储于企业部署的服务器中，我们采取访问控制、传输加密等必要措施保护数据安全。'
          '数据保留期限遵循企业管理制度及法律法规要求。',
    ),
    MapEntry(
      '五、信息的共享',
      '除为完成业务流程而在企业内部按权限共享外，我们不会向第三方出售或提供您的个人信息，'
          '法律法规另有规定的除外。',
    ),
    MapEntry(
      '六、您的权利',
      '您可在应用内查看、更正本人录入的信息。如需删除数据、注销账号或了解数据处理情况，'
          '请联系企业管理员。',
    ),
    MapEntry(
      '七、政策更新',
      '本政策可能随功能调整而更新，更新后将在应用内公布。',
    ),
  ];
}
