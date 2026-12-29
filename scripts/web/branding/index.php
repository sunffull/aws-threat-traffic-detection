<?php
/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * DVWA (index.php) - https://github.com/digininja/DVWA
 * Modified by the CNB Project Team on 2026-11-17.
 * Replace the home page with the CNB banking lab dashboard.
 */

define( 'DVWA_WEB_PAGE_TO_ROOT', '' );
require_once DVWA_WEB_PAGE_TO_ROOT . 'dvwa/includes/dvwaPage.inc.php';

dvwaPageStartup( array( 'authenticated' ) );

$page = dvwaPageNewGrab();
$page[ 'title' ]   = '홈' . $page[ 'title_separator' ].$page[ 'title' ];
$page[ 'page_id' ] = 'home';

$currentUserName = htmlspecialchars( dvwaCurrentUser(), ENT_QUOTES, 'UTF-8' );

$page[ 'body' ] .= "
<div class=\"body_padded\">
	<div class=\"home_greeting\">
		<h1>{$currentUserName} 님, 안녕하세요</h1>
		<p>CNB 가상은행 인터넷뱅킹입니다. 왼쪽 메뉴에서 이용할 서비스를 선택해 주세요.</p>
	</div>

	<div class=\"home_grid\">
		<div class=\"home_section\">
			<h2>공지사항</h2>
			<ul class=\"notice_list\">
				<li>
					<div class=\"notice_head\"><h3><span class=\"notice_category\">[점검]</span> 정기 시스템 점검 안내</h3><span class=\"notice_date\">2026.11.16</span></div>
					<p>11월 22일(일) 00:00부터 06:00까지 시스템 점검으로 인터넷뱅킹 조회·이체 서비스를 잠시 이용하실 수 없습니다. 점검 시간은 작업 상황에 따라 앞당겨지거나 늦어질 수 있습니다.</p>
				</li>
				<li>
					<div class=\"notice_head\"><h3><span class=\"notice_category\">[보안]</span> 안전한 인터넷뱅킹을 위한 보안 수칙</h3><span class=\"notice_date\">2026.11.10</span></div>
					<p>비밀번호는 다른 사이트와 다르게 정하고 주기적으로 바꿔 주세요. PC방 등 공용 PC에서는 로그인을 피하고, 이용 후에는 반드시 로그아웃해 주세요.</p>
				</li>
				<li>
					<div class=\"notice_head\"><h3><span class=\"notice_category\">[주의]</span> 기관 사칭 금융사기에 주의하세요</h3><span class=\"notice_date\">2026.11.03</span></div>
					<p>CNB 가상은행은 전화나 문자로 비밀번호, 보안매체 번호, 원격 제어 앱 설치를 요구하지 않습니다. 이런 요구를 받으면 응하지 말고 바로 통화를 끊어 주세요.</p>
				</li>
			</ul>
		</div>

		<div class=\"home_aside\">
			<div class=\"home_section\">
				<h2>자주 찾는 서비스</h2>
				<ul class=\"quick_list\">
					<li><a href=\"vulnerabilities/sqli/\">고객 조회 <span>고객번호로 조회</span></a></li>
					<li><a href=\"vulnerabilities/xss_r/\">고객명 확인 <span>이름 확인</span></a></li>
					<li><a href=\"vulnerabilities/xss_s/\">고객의 소리 <span>의견 남기기</span></a></li>
					<li><a href=\"vulnerabilities/csrf/\">비밀번호 변경 <span>로그인 비밀번호</span></a></li>
				</ul>
			</div>

			<div class=\"home_section\">
				<h2>실습 환경 안내</h2>
				<p>이 사이트는 보안 관제 실습을 위해 만든 가상 은행입니다. 실제 금융 거래는 이루어지지 않으며, 화면의 고객 정보는 모두 합성 데이터입니다.</p>
			</div>
		</div>
	</div>
</div>";

dvwaHtmlEcho( $page );

?>
