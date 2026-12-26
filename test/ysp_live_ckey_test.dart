import 'package:flutter_test/flutter_test.dart';

import 'package:gleamtv/data/ysp_live_ckey.dart';

void main() {
  test('纯 Dart cKey 与原生库参考输出逐字节一致', () {
    const vectors = <Map<String, Object>>[
      {
        'ts': 1764000000,
        'cnlid': '2030868901',
        'guid': '',
        'expected': '--01iyiuqtRL1wfCZa-I1IkcXH-2Q4M5gg--f98YhMGyeY4rHKzZQi2GyYlc4uJAeklwvLvJCNdfRh41nF7z3VgMGt7Pm4u4z63briYXZHCHP6Tf8bFTfQKFv8GvsWfc3DPq7M2IxJNT23nkkTeMOZy6y8n9BWuw2J-x59fpnNruedpvryeJn2Akkh1-2CZPhfIyO_tRxdMRJd8tn1bv9TN1r9uBBYPQHPtznOLNHbP36rTgSGn8rgMQW6SJEnz7OgzGS_CGi-WPWaj0SYZ4zGW5Rx50kGYq0tDcaZ3BlfZTxqh-AZ322IfbmRrDqV6tX7mYKDdwz6Nz_KIeJztgJKlxqma4evcb74Am2ne9Gtz6uweXFGtVJ0GDaMz2I3P_cDQLkSmZTaF0ontQh_eZeCsdLLE4HsSPzAhsVxC_W5tHxbDzE36o4jrvM2WCFxUxN-gXTR3pykc60dpR5mJZMF8vZuShMfqckbRS1xyrTPXBjODsWtySEyhGcGpTxO_377rGPak89rleUBBnhwWr-LHy6-m0UEydEJOUFMM_fSk4ej0jJfYUCoBkYodmcWz1xDpkcUlaCnGQMOVfU6phJTU-ZNJ3_nnP4i7726rdueWZkeOMkWVL_sDH3NyW0trD53FN8ZAlqblVDb8HWtgotM3gPBN5OIda4DonR0EV4Q',
      },
      {
        'ts': 1764000000,
        'cnlid': '600001859',
        'guid': '',
        'expected': '--01iyiuqtRL1wfCZa-I1IkcXH-2Q4M5gg--f98YhMGyeY4rHKzZQi2GyYlc4uJAeklwvLvJCNdfRh4XYe_AR7WhhcYFG2tlwj_2tddnqHAT9Vf0L4awQ335or5Wp6lxAHkdQ78TFDwdzaNs0CKeA5Bchot3pxC7OTV5g8C-bOALD-ssunPqtiS9GkuWMqtzlLHcZ_o334pk4wmJ0QLjlW_RwZ7x6ffKO5veT-dO8LcLKPUVdXm52Jg-RMvllRgY9IB22_GfRWa9rlprU-uiqko_n95S6h8FjXAmwUw03pguGu6b7ssV6xsxON4MtMFW7p5RWw_6icwBOfG_vEDtxVs4glMWjm70XAjwiul6g3ImH64EdUWBZ-liHL3AVZk2MaG4EddTwGRoD5rbrmZPSyuk4MCz7-ZLPqFs_3yVJRIJDjMb5dHH8x5eg6Hl2xiLhEbUb9wLt9_Yf4iiTp7yFzQo1l_NpKvz9DU5QyXaVUrYKebAEgECkQQ04eG6S17OB9hhOH7oteJqtLrVAUI-DO46IHxOlP4jxqmuwiWTQYvNACpOHvZlA2LdirTv0asLqgywZvLr56IC5DJJfDzBWDmwwhLEWbQgfM4wi2QOPiywJSKU2Q6EIA44pEYWREUQdspdeH7V70uQ5tAeRaqZrQHdJnU8MMSwblfxOctg5g',
      },
      {
        'ts': 1764000001,
        'cnlid': '2030868902',
        'guid': '0123456789abcdef0123456789abcdef',
        'expected': '--01iyiuqtRL1wfCZa-I1IkcXH-2Q4M5gg--ruooUH23d0Cs6j6ZhyspJiTxk-4KOW-rlaeNUv4IrYTsJ_QfAuEh5Nm9dJaC7bwb9cEpy0BicfuqxhL0Od32AOzl-q7UrxPOqY4JFr6VEPKK0cPTGRd2Qk4cKVhFH5UIzNKy7CtNJyX8JmNqlTn-F5g8ule4mpXVtH1hLqg3qcqJjG55FcGkVqINqeynInWfma_eZnv8HUUS1mW051_THXwQw43fz0mdd2C9TM-8WtnMRtP2sd6JP65gNha2aedWuL4tGTbxss7wv9-DvW2qEYbjvG857uBdJtigZMZD93o2AwZ_brAMZknTZHDI29lVQaNmu5jVQlQTWKcvAILr_Ekq1-VCDJwRlyhbn8U2e2-OHCLLVtwyHMDMOzVp2RlXVA2nHTkBYTOtTkl8xDNXeNqTV7dPIHNyLxulCiQDZ-g1fzFR9023l_VDPcChuvsAYJAIXupON4JQsuOiR9LKUNZ5H5Fi4BNjadh9bAljoUDrTpmGeIzBzEcvKiGJ3y6d_HX6iGAnUmOCgyCTrX6YP2i1JIzvTEYJnwJlpZ6wWIehiSshxV4KydutCXOAGjNZxstQ9jh-pcTRxesBynyUR1M9GPHk6P_ydchRNh93BUTr9I7sgMSW9lUCSN8R9VMwbY7uWg',
      },
      {
        'ts': 1700000000,
        'cnlid': '2050898603',
        'guid': 'abcdef0123456789ABCDEF0123456789',
        'expected': '--01iyiuqtRL1wfCZa-I1IkcXH-2Q4M5gg--B7-_6Siijo-Vx6rVczHXi7wnqtByolp_tZujnbCfMwKMo9sQRjLjo-JFntTirSz-LrH1XQJzWlGwXswDcBF5vgEIWDrRcOqyjUPb-JKWKzSW_oRF_g4KQByWrSZo2yrlVKFgUUkHob310xfDZQ03FBL7bQChcAGoMS-Jfp-LIDeEJ24mBprM8XzatR5W6IVD0XGzN5y0dCVGK-US0QW-K_A-FzLLhlwO4nZ-wKSxkLJeAMLSV1CYbJbOGNgxfIBJAy0sDKGx8pLDup6w6YNIdHNx8dwzOEQmnDAYB-GUXyDDxP50pxIgnQ7a6Rm0RgnnGlbYs_mBWGtqniB1ctnBRMzwFMKSYzIlkbkm3Ye35Giu513oaYQkStFfGBPe8-cRcfMIGOfRsuI9HcwzB9NP0yeHBR93H6x9e0H0-USlOV130UG2nWiVqMvgEsmtaqBV3V85pBXuwbE7MHKegm49OZaTrxuwPEgzYEjE5fCP0m9FDsEgPdchVtOWeu-9lorw7wyRlgK0ImsK3aoYZCx-M2qkErY2Rq2DtJwHoVVHdbwb0w6WWEBKfEChMU990t9ZSeX8Yu0d5ov0blZW1Rs-WNSCnlRGO6Fkv4x2edRJPGcWaWyIuo6oFba9NCHu-kaEFPL-_Q',
      },
      {
        'ts': 1730000000,
        'cnlid': '',
        'guid': '',
        'expected': '--01iyiuqtRL1wfCZa-I1IkcXH-2Q4M5gg--lSJn8A9_3MVf4sH2TwV5kpQ3AlENix4jkErCOlsSoAhcj3WdbQcuXKpZnYHy-_vn6x0aCHQGclPx-mpJg3gmd2wh24H_epOLOI8HZpsxkAUzZg8jGhHKljOB68UH3ZFMsFZY83anf-Sl_tsVWIGHxKL2_EyTE_PlPn0XECk1mBdyW92cjg9R1_27VdJbGvTIy2H_akCzzHolw3cnpdhleaTO6cq8OLe5YIiYUHqoQTsX8yFh6EIlEkxt03qDgGiR8WRhlWbpFhZ3APacTdcyQjTPU_00uHA7mLQhK7iTaewJb2zmE0w2Mr-ef_HeVOl9rHKsmAkuSwEqebry197ImXQ_bxYSWtqRzyp1GNwu4Bdasbr521kddi31Mg5UjPi1Prfau-XaVJ2gefjAwMrWogaYTqEUDRa8kBGjC1EpML89miE4cT5_XheGbyRHViXpl_6R6b7m8JxX_ka2v93PfKxbvs6TbHT6n09KgmwsPFGQJ2b-n4Mr89mp1j2CgxbI7hVqcSZo3SPzHccJvioMggHYC9kCLiA2yTmxh-VVhu9GykghXbFGHlpJNpJW8bbTlcmvavqyJK6tW03h5MFzYiSngTALS8lB3GZ7-SYPBLYhgUJZMJSZmjDHHWF4ArkiLWyHEg',
      },
      {
        'ts': 0,
        'cnlid': 'abcdefghij',
        'guid': '',
        'expected': '--01iyiuqtRL1wfCZa-I1IkcXH-2Q4M5gg--XyIPdZcWpNoIoSe-gg0mOPzzbPj3a1tcTKkV_P0FT_SE4OXOWNYfLM_WvMoUZTvljFh2Yr1UoiarfiACYhzqoehaG7wsHRWyg20RhTsg_Yz2u6Z8JvRd7VkUgLztZOH9Q0syzZTJeE7VEEG8U9wTQdIYaJsnFJi3SM84jO2Qs3PrkI2gYExqcL2g4xmuetd3YzjXEN8WZ8-corQh6celhH6QMhlGbsDcTkreUaiJFpHhKTHYv0CNjXUe7c57FkUR_s7_rUBw691_nbHyjsVcnZsS98Ro3SvPyJOm02P9synzLBNpfcQVtOdZKjdUODcE5eovXwsK8EgNNMCcxF6lekOeLwRMuAHkRmyHWlvO3s2YzkhIDGN3Vk-w-YTP4S3DOMu4QHKMJ48zFT2YQIJxkNX7Wyfvy7HhsESf1cVkU1bBs56Qi8rHvc-ywzCKp7W2T8ZlW5gPpbs5D8k4X7W8f46XCNWMk6tpRgcbZ9pnRD-BJcdydMR2y1QCp2Oul0E40QvDMPDwLgQp4Tn4iVo_qBDcwDkzUPqZF_XO-c5fDsvan5-_axQvOSe4AGRD6NpyqK18MlWT88fmdWJS4np_MLGJlwn9QVJ3l9LXlvaZb_GVDd1Tw3WtUK75PTg819uvILJy7Q',
      },
      {
        'ts': 2348641044,
        'cnlid': '3613679473',
        'guid': 'b8cd20a38884de82c88d0ac95',
        'expected': '--01iyiuqtRL1wfCZa-I1IkcXH-2Q4M5gg--JG3eAG-RI3T4Qg4JrzVFpvaHpiFjaGn3oby1pe2V-AlLZZfPtclWAMLifBnOYhAx5oekmmTQ-tgTdunsyN18yO1qaauYOtXNVpizMHUiEpvTBKMK0DiosZGvOApdi-g6lXS_Nf2lVBQssLUArXTxdF8s_Ace1Dv3IwngDUoD59LmTn6bqGxx9MuvpzjKodiThZNifw4pbXGFosVKVFpiDz5wfUtruw8PzBWFThfLb2X3dAiOOYiEmUmQ8YtTimsNKt64zs3XhKGa1hMjcSTFJb3rf2WbM4Y2kYYxLAPMySnIEqHXDQhq3fpUYLxGu7KUwROExlQlBvihZKmpGj5qbqeLxoZp-wJTkLR7wF9UUC1tPEn5aZvKa0CC57iGDV1EEe-VLHV_derqngg6XDb8Kht1wnVPy60_XTl-2-vCXsLle828YTUtIhN9IgJCAXzqB6mbsvlMG0-JToizaIgpwMxZDMQ6hDqd-Flq53_P3FyGLTuxaWS1Wmoa43ufBxqQypCR-PR6XjX539UhKJThG2IbqwixaJHvlSb2mrjvvJVJ6Ft_3c7xFudpiC2XciYIxUfwip6-VQRG_Ae78VEzc1DRNntM_RfaSRS9J-us4uXqjS6SSlosK048KZnU5SwDHnXueA',
      },
      {
        'ts': 1764000000,
        'cnlid': '9405053087',
        'guid': '0123456789abcdef0123456789abcdef',
        'expected': '--01iyiuqtRL1wfCZa-I1IkcXH-2Q4M5gg--f98YhMGyeY4rHKzZQi2GyYlc4uJAeklwvLvJCNdfRh5SLURIvwNMUhqVwrnEpT9gB3qbcQICvhufFqo12eWjt4EzBRTn_1tWehg30Ypv7A2X3lCQvvKDrdYYa4SE8rMj5lHM7rxB6g9w-tGVg_L_9MkYb-TeK3D_QZGdQGaGfxVr-bQ_fykupPaMCOC-6mhmzCOpmgQZZayzMptwZGExJmvRTLuHkJIZvbK6XHVp6B3h5FRDSWb4m2l1x821zultL_WFr1e2ISk2tjMueIX0T725IXThp4bvTSGxv2Zh9x1O61NhD6xxYYH40VtUz5RpJW2mD_1zJyXGUvia-SguREeE7uO4qERrX_Uur9GZBin3Njd0y2bVN-lpZ3VleAU9UGGW4xFfHXGsuvJiLS80KCWsqe1aXtT-lKydXgh8iiXFCU-APylvGI7uQ42TJLG019ZBpm6kST0-9_QzT5SljMxm5AluGB6U4RU3pfw7plyKxWF61Z-xYZXZZt52nGAsZMb59th8YHEkxUHShJzemimkhSJ0jBWMcq7dScObyzmo51A0OGsJ9juss9yiggbZgS9n24KgsOw3Z3FrfiGSADiTIb8ENfUiTii5vhtrJlEtSeJ_x4Ayltgt34EeZSpcNd3R_A',
      },
    ];
    for (final v in vectors) {
      final got = YspLiveCKey().generate(
        v['ts'] as int,
        v['cnlid'] as String,
        v['guid'] as String,
      );
      expect(got, v['expected'], reason: 'ts=${v['ts']} cnlid=${v['cnlid']}');
      expect(got.length, 682);
      expect(got.startsWith('--01'), isTrue);
    }
  });

  test('连续调用保持 LCG 状态且输出可复现', () {
    final a = YspLiveCKey();
    final first = a.generate(1764000000, '2030868901', '');
    final second = a.generate(1764000001, '2030868902', '');
    final b = YspLiveCKey();
    expect(b.generate(1764000000, '2030868901', ''), first);
    expect(b.generate(1764000001, '2030868902', ''), second);
    expect(second, isNot(first));
  });
}
